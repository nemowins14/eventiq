"""Automated tests. Run them from the backend folder with: python -m pytest -v

TC-01 to TC-15 are the checks listed in Table 4.7 of the report.
A temporary database is used, so your real data is never touched.
GitHub also runs them on PostgreSQL, the database of the online version.
"""
import os
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))
os.environ["EVENTIQ_DB"] = os.getenv("EVENTIQ_TEST_DB") or f"sqlite:///{tempfile.mkdtemp()}/test.db"
os.environ.pop("EVENTIQ_ADMIN_PASSWORD", None)
os.environ["EVENTIQ_SECRET"] = "only-for-tests-only-for-tests-only-for-tests"

import pytest
from fastapi.testclient import TestClient

import security

security.HASH_ROUNDS = 1000  # faster tests

import db
import demo_history
import main


@pytest.fixture
def api():
    """A clean database with the demo data for every test."""
    db.Base.metadata.drop_all(db.engine)
    with TestClient(main.app) as client:
        yield client


# ---------------------------------------------------------------- helpers


def login(api, name):
    passwords = {"student": "Student123!", "organizer": "Organize123!", "admin": "Admin123!",
                 "member": "Member123!"}
    answer = api.post("/auth/login", json={"email": f"{name}@eventiq.test", "password": passwords[name]})
    return {"Authorization": "Bearer " + answer.json()["token"]}


def sign_up(api, name):
    answer = api.post("/auth/register", json={
        "name": f"Person {name}", "email": f"{name}@eventiq.test", "password": "Password1!"})
    assert answer.status_code == 201, answer.text
    return {"Authorization": "Bearer " + answer.json()["token"]}


def event_data(days=3, hour=10, **changes):
    start = datetime.now(timezone.utc).replace(hour=hour, minute=0, second=0, microsecond=0)
    start += timedelta(days=days)
    while (start + main.JORDAN).weekday() in main.CLOSED_DAYS:
        start += timedelta(days=1)
    return {"title": "Test event", "category": "Workshop", "venue_id": 1,
            "organization_id": 1, "starts_at": start.isoformat(),
            "ends_at": (start + timedelta(hours=2)).isoformat(), **changes}


def small_room(api, seats):
    """The number of seats comes from the venue, so a full event needs a small room."""
    room = {"name": f"Room with {seats} seats", "capacity": seats}
    return api.post("/admin/venues", json=room, headers=login(api, "admin")).json()["id"]


def published_event(api, **changes):
    event = api.post("/events", json=event_data(**changes), headers=login(api, "organizer")).json()
    answer = api.post(f"/admin/events/{event['id']}/approve", headers=login(api, "admin"))
    assert answer.status_code == 200, answer.text
    return event["id"]


def register(api, event_id, person):
    return api.post(f"/events/{event_id}/register", headers=person)


def scan(api, event_id, code, person):
    return api.post("/checkin", json={"event_id": event_id, "ticket_code": code}, headers=person)


# ---------------------------------------------------------------- Table 4.7


def test_tc01_health_check(api):
    assert api.get("/health").status_code == 200


def test_tc02_venues_need_login(api):
    assert api.get("/venues").status_code == 401


@pytest.mark.parametrize("person", ["student", "organizer"], ids=["tc03_student", "tc04_organizer"])
def test_login(api, person):
    assert api.get("/auth/me", headers=login(api, person)).json()["role"] == person


def test_tc05_student_cannot_create_event(api):
    assert api.post("/events", json=event_data(), headers=login(api, "student")).status_code == 403


def test_tc06_list_published_events(api):
    answer = api.get("/events", headers=login(api, "student"))
    assert answer.status_code == 200
    assert {event["status"] for event in answer.json()} == {"published"}


def test_tc07_tc08_tc09_register_once_and_get_ticket(api):
    student = login(api, "student")
    assert register(api, 1, student).status_code == 201
    assert register(api, 1, student).status_code == 409
    tickets = api.get("/registrations/me", headers=student)
    assert tickets.status_code == 200
    assert len(tickets.json()) == 1 and tickets.json()[0]["ticket_code"]


def test_tc10_tc11_tc12_ticket_works_once(api):
    organizer = login(api, "organizer")
    code = register(api, 1, login(api, "student")).json()["ticket_code"]
    assert scan(api, 1, "wrong-code", organizer).status_code == 404
    assert scan(api, 1, code, organizer).status_code == 200
    assert scan(api, 1, code, organizer).status_code == 409


def test_tc13_tc14_venue_conflict(api):
    organizer = login(api, "organizer")
    assert api.post("/events", json=event_data(hour=10), headers=organizer).status_code == 201
    assert api.post("/events", json=event_data(hour=11), headers=organizer).status_code == 409
    # Starting exactly when the first event ends is allowed.
    assert api.post("/events", json=event_data(hour=12), headers=organizer).status_code == 201


def test_tc15_event_larger_than_venue(api):
    """The venue decides the number of seats, so an event cannot be larger than the venue."""
    answer = api.post("/events", json=event_data(capacity=201), headers=login(api, "organizer"))
    assert answer.status_code == 201 and answer.json()["capacity"] == 200


# ---------------------------------------------------------------- complete workflows


def test_approval_makes_event_visible(api):
    organizer, student, admin = (login(api, name) for name in ("organizer", "student", "admin"))
    event_id = api.post("/events", json=event_data(), headers=organizer).json()["id"]

    def visible():
        return event_id in [event["id"] for event in api.get("/events", headers=student).json()]

    assert not visible()
    assert register(api, event_id, student).status_code == 400
    assert api.post(f"/admin/events/{event_id}/approve", headers=organizer).status_code == 403
    assert api.post(f"/admin/events/{event_id}/approve", headers=admin).status_code == 200
    assert visible()


def test_waiting_list_gets_the_free_seat(api):
    event_id = published_event(api, venue_id=small_room(api, 1))
    first, second, third = sign_up(api, "a"), sign_up(api, "b"), sign_up(api, "c")
    registration = register(api, event_id, first).json()
    assert register(api, event_id, second).json()["status"] == "waitlist"
    assert register(api, event_id, third).json()["status"] == "waitlist"

    api.post(f"/registrations/{registration['id']}/cancel", headers=first)
    second_ticket = api.get("/registrations/me", headers=second).json()[0]
    assert second_ticket["status"] == "confirmed" and second_ticket["ticket_code"]
    assert api.get("/registrations/me", headers=third).json()[0]["status"] == "waitlist"
    # The cancelled ticket no longer works.
    assert scan(api, event_id, registration["ticket_code"], login(api, "organizer")).status_code == 404


def test_ticket_for_another_event_is_refused(api):
    code = register(api, 1, login(api, "student")).json()["ticket_code"]
    assert scan(api, 2, code, login(api, "organizer")).status_code == 404


def test_reports_tasks_expenses_and_feedback(api):
    organizer, student = login(api, "organizer"), login(api, "student")
    ticket = register(api, 1, student).json()
    feedback = f"/registrations/{ticket['id']}/feedback"
    assert api.post(feedback, json={"rating": 4}, headers=student).status_code == 403
    scan(api, 1, ticket["ticket_code"], organizer)
    assert api.post(feedback, json={"rating": 4}, headers=student).status_code == 201
    assert api.post(feedback, json={"rating": 5}, headers=student).status_code == 409

    report = api.get("/events/1/insights", headers=organizer).json()
    assert report == {"confirmed": 1, "waitlist": 0, "checked_in": 1,
                      "attendance_rate": 100.0, "average_rating": 4.0}

    task = api.post("/events/1/tasks", json={"title": "Print posters"}, headers=organizer).json()
    assert api.patch(f"/tasks/{task['id']}", json={"done": True}, headers=organizer).json()["done"]
    for amount in (10.5, 4.5):
        api.post("/events/1/expenses", json={"title": "Snacks", "amount": amount}, headers=organizer)
    assert api.get("/events/1/expenses", headers=organizer).json()["total"] == 15


def test_edit_and_cancel_event(api):
    organizer, student = login(api, "organizer"), login(api, "student")
    event_id = published_event(api)
    register(api, event_id, student)
    changed = api.patch(f"/events/{event_id}", json=event_data(days=13, title="New title"), headers=organizer)
    assert changed.status_code == 200 and changed.json()["title"] == "New title"
    assert api.post(f"/events/{event_id}/cancel", headers=organizer).status_code == 200
    assert api.get("/registrations/me", headers=student).json()[0]["status"] == "cancelled"
    titles = [note["title"] for note in api.get("/notifications", headers=student).json()]
    assert titles == ["Event cancelled", "Event changed", "Registration confirmed"]


# ---------------------------------------------------------------- version 1.1


def new_notifications(api, person):
    return api.get("/notifications/count", headers=person).json()["new"]


def add_member(api, by, email, access, club=1, **account):
    return api.post(f"/organizations/{club}/team", headers=by,
                    json={"email": email, "access": access, **account})


def test_student_cannot_be_at_two_events_at_the_same_time(api):
    student = login(api, "student")
    first = published_event(api, hour=10, venue_id=1)
    overlap = published_event(api, hour=11, venue_id=2)
    after = published_event(api, hour=12, venue_id=1)
    assert register(api, first, student).status_code == 201
    refused = register(api, overlap, student)
    assert refused.status_code == 409 and "at this time" in refused.json()["detail"]
    assert register(api, after, student).status_code == 201  # starts when the first one ends


def test_two_events_requested_at_the_same_moment(api):
    """Even if both buttons are pressed together, only one registration is accepted."""
    student = sign_up(api, "fast")
    events = [published_event(api, hour=10, venue_id=1), published_event(api, hour=11, venue_id=2)]
    with ThreadPoolExecutor(10) as pool:
        codes = [a.status_code for a in pool.map(lambda e: register(api, e, student), events * 5)]
    assert sorted(codes) == [201] + [409] * 9


def test_end_event(api):
    organizer, student = login(api, "organizer"), login(api, "student")
    ticket, other = register(api, 1, student).json(), sign_up(api, "late")
    unused = register(api, 1, other).json()
    scan(api, 1, ticket["ticket_code"], organizer)
    assert api.post("/events/1/end", headers=student).status_code == 403
    assert api.post("/events/1/end", headers=organizer).json()["status"] == "completed"
    assert api.post("/events/1/end", headers=organizer).status_code == 409
    assert scan(api, 1, unused["ticket_code"], organizer).status_code == 409
    assert register(api, 1, sign_up(api, "later")).status_code == 400
    assert 1 not in [event["id"] for event in api.get("/events", headers=student).json()]
    assert api.get("/notifications", headers=student).json()[0]["title"] == "How was the event?"
    assert api.post(f"/registrations/{ticket['id']}/feedback", json={"rating": 5},
                    headers=student).status_code == 201


def test_feedback_is_shown_to_organizer_and_admin(api):
    organizer, admin, student = (login(api, n) for n in ("organizer", "admin", "student"))
    ticket = register(api, 1, student).json()
    scan(api, 1, ticket["ticket_code"], organizer)
    before = new_notifications(api, organizer), new_notifications(api, admin)
    api.post(f"/registrations/{ticket['id']}/feedback", headers=student,
             json={"rating": 4, "comment": "Very useful"})
    assert (new_notifications(api, organizer), new_notifications(api, admin)) == (
        before[0] + 1, before[1] + 1)
    for person in (organizer, admin):
        feedback = api.get("/events/1/feedback", headers=person).json()
        assert [(f["rating"], f["comment"]) for f in feedback] == [(4, "Very useful")]
    assert api.get("/events/1/feedback", headers=student).status_code == 403


def test_notification_count(api):
    student = login(api, "student")
    assert new_notifications(api, student) == 0
    register(api, 1, student)
    assert new_notifications(api, student) == 1
    api.post("/notifications/read-all", headers=student)
    assert new_notifications(api, student) == 0


def test_member_can_only_check_tickets(api):
    member = login(api, "member")
    code = register(api, 1, login(api, "student")).json()["ticket_code"]
    assert api.get("/auth/me", headers=member).json()["can_organize"] is False
    assert api.get("/events/mine", headers=member).json()[0]["access"] == "scanner"
    refused = [
        api.post("/events", json=event_data(), headers=member),
        api.patch("/events/1", json=event_data(), headers=member),
        api.post("/events/1/end", headers=member),
        api.post("/events/1/cancel", headers=member),
        api.get("/events/1/feedback", headers=member),
        api.get("/events/1/expenses", headers=member),
        api.get("/organizations/1/team", headers=member),
        add_member(api, member, "student@eventiq.test", "organizer"),
    ]
    assert [answer.status_code for answer in refused] == [403] * len(refused)
    assert scan(api, 1, code, member).status_code == 200


def test_main_organizer_manages_the_team(api):
    leader, admin = login(api, "organizer"), login(api, "admin")
    email = "new@eventiq.test"
    assert add_member(api, leader, email, "scanner").status_code == 400  # name and password needed
    added = add_member(api, leader, email, "organizer", name="New Person", password="Password1!")
    assert added.status_code == 201 and added.json()["created"]
    answer = api.post("/auth/login", json={"email": email, "password": "Password1!"}).json()
    person = {"Authorization": "Bearer " + answer["token"]}
    assert answer["user"]["can_organize"]
    assert api.post("/events", json=event_data(), headers=person).status_code == 201

    # An organizer cannot manage the team, and nobody can reach another club.
    assert add_member(api, person, "student@eventiq.test", "scanner").status_code == 403
    assert add_member(api, leader, "student@eventiq.test", "scanner", club=2).status_code == 403
    # Only the administrator chooses main organizers.
    assert add_member(api, leader, email, "leader").status_code == 403
    assert add_member(api, admin, email, "leader").status_code == 201
    remove = f"/organizations/1/team/{added.json()['id']}/remove"
    assert api.post(remove, headers=leader).status_code == 403
    assert api.post(remove, headers=admin).status_code == 200
    assert api.get("/auth/me", headers=person).json()["role"] == "student"
    assert api.post("/events", json=event_data(days=6), headers=person).status_code == 403


def test_admin_sees_and_blocks_accounts(api):
    admin, student = login(api, "admin"), login(api, "student")
    accounts = {a["email"]: a for a in api.get("/admin/users", headers=admin).json()}
    assert set(accounts) == {f"{n}@eventiq.test" for n in ("admin", "member", "organizer", "student")}
    assert accounts["organizer@eventiq.test"]["clubs"][0]["access"] == "leader"
    assert api.get("/admin/users", headers=login(api, "organizer")).status_code == 403

    def block(name, value):
        return api.patch(f"/admin/users/{accounts[name + '@eventiq.test']['id']}",
                         json={"blocked": value}, headers=admin).status_code

    assert block("admin", True) == 409
    assert block("student", True) == 200
    assert api.get("/events", headers=student).status_code == 401
    data = {"email": "student@eventiq.test", "password": "Student123!"}
    assert api.post("/auth/login", json=data).status_code == 403
    assert block("student", False) == 200
    assert api.post("/auth/login", json=data).status_code == 200


def test_change_own_password(api):
    student = login(api, "student")
    change = {"old_password": "wrong", "new_password": "Different1!"}
    assert api.post("/auth/password", json=change, headers=student).status_code == 400
    change["old_password"] = "Student123!"
    assert api.post("/auth/password", json=change, headers=student).status_code == 200
    assert api.post("/auth/login", json={"email": "student@eventiq.test",
                                         "password": "Different1!"}).status_code == 200


def test_upgrade_from_version_1_0(api):
    """A database made by version 1.0 keeps its accounts and gets the new column."""
    with db.engine.begin() as connection:
        connection.execute(db.text("ALTER TABLE users DROP COLUMN blocked"))
        connection.execute(db.text("UPDATE memberships SET org_role = 'organizer'"))
    db.setup_database()
    admin = login(api, "admin")
    accounts = {a["email"]: a for a in api.get("/admin/users", headers=admin).json()}
    assert len(accounts) == 4 and not accounts["student@eventiq.test"]["blocked"]
    assert accounts["organizer@eventiq.test"]["clubs"][0]["access"] == "leader"


@pytest.mark.parametrize("hour, minutes, status", [
    (12, 120, 201),      # 15:00 to 17:00 in Jordan
    (12, 121, 400),      # one minute too long
    (15, 60, 400),       # 18:00 to 19:00
    (8, 24 * 60, 400),   # ends the next day
    (5, 60, 201),        # 8:00 to 9:00
])
def test_events_end_before_the_university_closes(api, hour, minutes, status):
    start = datetime.fromisoformat(event_data(hour=hour)["starts_at"])
    data = event_data(hour=hour, ends_at=(start + timedelta(minutes=minutes)).isoformat())
    organizer = login(api, "organizer")
    answer = api.post("/events", json=data, headers=organizer)
    assert answer.status_code == status
    if status == 400:
        assert "closes at 17:00" in answer.json()["detail"]
        event_id = api.post("/events", json=event_data(), headers=organizer).json()["id"]
        assert api.patch(f"/events/{event_id}", json=data, headers=organizer).status_code == 400


def test_older_late_event_can_still_be_edited(api):
    organizer = login(api, "organizer")
    late = event_data(hour=16)
    event_id = api.post("/events", json=event_data(), headers=organizer).json()["id"]
    with db.Session(db.engine) as session:
        event = session.get(db.Event, event_id)
        event.starts_at = main.to_utc(datetime.fromisoformat(late["starts_at"]))
        event.ends_at = main.to_utc(datetime.fromisoformat(late["ends_at"]))
        session.commit()
    assert api.patch(f"/events/{event_id}", json={**late, "title": "New title"}, headers=organizer).status_code == 200
    later = event_data(hour=17)
    assert api.patch(f"/events/{event_id}", json=later, headers=organizer).status_code == 400


@pytest.mark.parametrize("weekday, status", [(3, 201), (4, 400), (5, 400), (6, 201)])
def test_closed_on_friday_and_saturday(api, weekday, status):
    organizer = login(api, "organizer")
    start = datetime.now(timezone.utc).replace(hour=9, minute=0, second=0, microsecond=0) + timedelta(days=20)
    start += timedelta(days=(weekday - start.weekday()) % 7)
    times = {"starts_at": start.isoformat(), "ends_at": (start + timedelta(hours=1)).isoformat()}
    answer = api.post("/events", json=event_data(**times), headers=organizer)
    assert answer.status_code == status
    assert status == 201 or "closed on Friday" in answer.json()["detail"]
    # Moving an event to a closed day is refused too.
    event_id = api.post("/events", json=event_data(), headers=organizer).json()["id"]
    assert api.patch(f"/events/{event_id}", json=event_data(**times, venue_id=2),
                     headers=organizer).status_code == (200 if status == 201 else 400)


def test_category_comes_from_the_list(api):
    organizer = login(api, "organizer")
    names = api.get("/categories", headers=organizer).json()
    assert "Bazaar" in names and "Miscellaneous" in names
    assert api.post("/events", json=event_data(category="anything"), headers=organizer).status_code == 400
    event_id = api.post("/events", json=event_data(category="Bazaar"), headers=organizer).json()["id"]
    with db.Session(db.engine) as session:
        session.get(db.Event, event_id).category = "Old category"
        session.commit()
    old = event_data(category="Old category")  # events from older versions can still be edited
    assert api.patch(f"/events/{event_id}", json=old, headers=organizer).status_code == 200


def test_event_needs_a_venue(api):
    organizer = login(api, "organizer")
    assert api.post("/events", json=event_data(venue_id=None), headers=organizer).status_code == 422
    assert api.post("/events", json=event_data(venue_id=99), headers=organizer).status_code == 404


def test_venue_availability(api):
    organizer = login(api, "organizer")
    data = event_data(days=20, hour=9)  # 12:00 to 14:00 in Jordan
    event_id = api.post("/events", json=data, headers=organizer).json()["id"]

    def venues(start, end, **more):
        day = data["starts_at"][:11]
        params = {"starts_at": f"{day}{start}:00Z", "ends_at": f"{day}{end}:00Z", **more}
        answer = api.get("/venues/availability", params=params, headers=organizer).json()
        return {venue["name"]: venue for venue in answer}

    def hours(ranges):
        return [(item["starts_at"][11:16], item["ends_at"][11:16]) for item in ranges]

    hall = venues("10:00", "11:00")["Friendship Auditorium"]
    assert not hall["free"] and hours(hall["occupied"]) == [("09:00", "11:00")]
    assert hours(hall["free_times"]) == [("05:00", "09:00"), ("11:00", "14:00")]  # 8-12 and 14-17
    assert venues("10:00", "11:00")["PC Lab"]["free"]
    assert venues("11:00", "12:00")["Friendship Auditorium"]["free"]  # starts when the other ends
    assert venues("10:00", "11:00", event_id=event_id)["Friendship Auditorium"]["free"]
    api.post(f"/events/{event_id}/cancel", headers=organizer)
    assert venues("10:00", "11:00")["Friendship Auditorium"]["free"]
    assert api.get("/venues/availability", headers=login(api, "student")).status_code in (403, 422)


def test_old_venues_are_removed(api):
    """Hall A and Lab 1 disappear. Their events move to a hall that is free."""
    with db.Session(db.engine) as session:
        old = db.Venue(name="Hall A", building="Main Building", capacity=1)
        session.add_all([old, db.Venue(name="Lab 1", capacity=30)])
        session.commit()
        old_id = old.venue_id
    coming = published_event(api, venue_id=old_id)
    people = [sign_up(api, name) for name in ("a", "b")]
    assert [register(api, coming, p).json()["status"] for p in people] == ["confirmed", "waitlist"]
    published_event(api, venue_id=1)  # the auditorium is taken at the same time
    past = finished_event(4, 4, capacity=8, venue_id=old_id)
    for _ in range(2):  # starting again changes nothing
        with db.Session(db.engine) as session:
            main.remove_old_venues(session)
    organizer = login(api, "organizer")
    names = [venue["name"] for venue in api.get("/venues", headers=organizer).json()]
    assert len(names) == 8 and "Hall A" not in names and "Lab 1" not in names
    event = api.get(f"/events/{coming}", headers=organizer).json()
    assert (event["venue_name"], event["capacity"], event["registered"]) == ("Luay Shamoot", 70, 2)
    event = api.get(f"/events/{past}", headers=organizer).json()
    assert (event["venue_name"], event["capacity"]) == ("Friendship Auditorium", 8)


def test_public_server_has_no_demo_accounts(api, monkeypatch):
    db.Base.metadata.drop_all(db.engine)
    monkeypatch.setenv("EVENTIQ_ADMIN_PASSWORD", "private-password")
    db.setup_database()

    def try_login(name, password):
        data = {"email": f"{name}@eventiq.test", "password": password}
        return api.post("/auth/login", json=data).status_code

    assert try_login("admin", "private-password") == 200
    assert try_login("admin", "Admin123!") == 401
    assert try_login("student", "Student123!") == 401

    # Changing the setting and starting again changes the password.
    monkeypatch.setenv("EVENTIQ_ADMIN_PASSWORD", "my-new-password")
    db.setup_database()
    assert try_login("admin", "my-new-password") == 200
    assert try_login("admin", "private-password") == 401
    assert try_login("organizer", "Organize123!") == 401


# ---------------------------------------------------------------- NFR-02 and NFR-03


def test_twenty_students_one_seat(api):
    """20 people register at the same moment for one seat. Exactly one gets it."""
    event_id = published_event(api, venue_id=small_room(api, 1))
    people = [sign_up(api, f"s{number}") for number in range(20)]
    with ThreadPoolExecutor(20) as pool:
        answers = list(pool.map(lambda person: register(api, event_id, person), people))
    statuses = [answer.json()["status"] for answer in answers]
    assert statuses.count("confirmed") == 1 and statuses.count("waitlist") == 19


def test_hundred_students_at_the_same_moment(api):
    """More requests than database connections. They wait for their turn, and nobody gets an error."""
    event_id = published_event(api, venue_id=small_room(api, 60))
    with db.Session(db.engine) as session:
        people = [db.User(name=f"Student {number}", email=f"crowd{number}@eventiq.test",
                          password_hash="not used") for number in range(100)]
        session.add_all(people)
        session.commit()
        headers = [{"Authorization": f"Bearer {security.create_token(person.user_id)}"} for person in people]
    with ThreadPoolExecutor(100) as pool:
        answers = list(pool.map(lambda person: register(api, event_id, person), headers))
    assert [answer.status_code for answer in answers] == [201] * 100
    statuses = [answer.json()["status"] for answer in answers]
    assert statuses.count("confirmed") == 60 and statuses.count("waitlist") == 40


def test_same_ticket_scanned_at_the_same_time(api):
    organizer = login(api, "organizer")
    code = register(api, 1, login(api, "student")).json()["ticket_code"]
    with ThreadPoolExecutor(10) as pool:
        codes = [a.status_code for a in pool.map(lambda _: scan(api, 1, code, organizer), range(10))]
    assert sorted(codes) == [200] + [409] * 9


@pytest.mark.parametrize("person", ["student", "other_club"])
def test_people_without_permission_are_refused(api, person):
    if person == "student":
        headers = login(api, "student")
    else:  # an organizer of organization 2 tries to manage events of organization 1
        headers = sign_up(api, "other")
        api.post("/admin/organizers", json={"email": "other@eventiq.test", "organization_id": 2},
                 headers=login(api, "admin"))
    attempts = [
        api.get("/events/1/attendees", headers=headers),
        api.get("/events/1/insights", headers=headers),
        api.post("/events", json=event_data(), headers=headers),
        api.patch("/events/1", json=event_data(), headers=headers),
        api.post("/events/1/cancel", headers=headers),
        api.post("/events/1/tasks", json={"title": "Task"}, headers=headers),
        scan(api, 1, "any-code", headers),
        api.post("/admin/venues", json={"name": "Room", "capacity": 5}, headers=headers),
    ]
    assert [answer.status_code for answer in attempts] == [403] * len(attempts)


def test_event_page_shows_my_registration(api):
    student = login(api, "student")
    event = api.get("/events/1", headers=student).json()
    assert event["my_registration"] is None and event["registration_open"]

    ticket = register(api, 1, student).json()
    mine = api.get("/events/1", headers=student).json()["my_registration"]
    assert (mine["status"], mine["ticket_code"]) == ("confirmed", ticket["ticket_code"])
    other = api.get("/events/1", headers=sign_up(api, "other")).json()
    assert other["my_registration"] is None

    api.post(f"/registrations/{ticket['id']}/cancel", headers=student)
    assert api.get("/events/1", headers=student).json()["my_registration"] is None


def test_started_event_is_closed_for_registration(api):
    student = login(api, "student")
    with db.Session(db.engine) as session:
        session.get(db.Event, 1).starts_at = main.now() - timedelta(minutes=5)
        session.commit()
    assert not api.get("/events/1", headers=student).json()["registration_open"]
    assert register(api, 1, student).status_code == 400


def test_tickets_say_when_feedback_was_given(api):
    organizer, student = login(api, "organizer"), login(api, "student")
    ticket = register(api, 1, student).json()
    scan(api, 1, ticket["ticket_code"], organizer)

    def given():
        return api.get("/registrations/me", headers=student).json()[0]["feedback_given"]

    assert given() is False
    api.post(f"/registrations/{ticket['id']}/feedback", json={"rating": 4}, headers=student)
    assert given() is True


# ---------------------------------------------------------------- open areas


def test_open_area_has_no_seat_limit(api):
    organizer, venue = login(api, "organizer"), 4  # Orange Square
    event_id = published_event(api, venue_id=venue)
    event = api.get(f"/events/{event_id}", headers=organizer).json()
    assert event["open_area"] and event["capacity"] == 0 and event["places_left"] > 0
    codes = [register(api, event_id, sign_up(api, f"b{n}")).json() for n in range(4)]
    assert {code["status"] for code in codes} == {"confirmed"}
    assert scan(api, event_id, codes[0]["ticket_code"], organizer).status_code == 200
    assert scan(api, event_id, codes[0]["ticket_code"], organizer).status_code == 409


def test_bazaar_does_not_clash_with_a_lecture(api):
    student = login(api, "student")
    bazaar, lecture = published_event(api, venue_id=4), published_event(api, venue_id=1)
    assert register(api, bazaar, student).status_code == 201
    assert register(api, lecture, student).status_code == 201


@pytest.mark.parametrize("venue, capacity, status", [(4, 0, 201), (1, 20, 400)])
def test_registration_during_the_event(api, venue, capacity, status):
    """People who walk by an open area can still register. A lecture is closed."""
    start = main.now() - timedelta(hours=1)
    event_id = finished_event(0, venue_id=venue, capacity=capacity, status="published",
                              starts_at=start, ends_at=start + timedelta(hours=3))
    student = login(api, "student")
    assert api.get(f"/events/{event_id}", headers=student).json()["registration_open"] is (status == 201)
    assert register(api, event_id, student).status_code == status


def test_moving_to_an_open_area_gives_everyone_a_ticket(api):
    event_id = published_event(api, venue_id=small_room(api, 1))
    people = [sign_up(api, f"m{n}") for n in range(3)]
    assert [register(api, event_id, p).json()["status"] for p in people] == ["confirmed"] + ["waitlist"] * 2
    organizer = login(api, "organizer")
    api.patch(f"/events/{event_id}", json=event_data(venue_id=4), headers=organizer)
    assert api.get(f"/events/{event_id}/insights", headers=organizer).json()["confirmed"] == 3
    back = api.patch(f"/events/{event_id}", json=event_data(venue_id=small_room(api, 2)), headers=organizer)
    assert back.status_code == 409  # three people do not fit on two seats


def test_open_areas_do_not_change_seats_filled(api):
    finished_event(5, 5, capacity=10)
    finished_event(9, 9, capacity=0, venue_id=4)
    data = api.get("/insights/report", headers=login(api, "organizer")).json()
    assert data["numbers"]["seats_filled"] == 50 and data["numbers"]["registered"] == 14


# ---------------------------------------------------------------- example events


def test_example_events(api):
    admin, path = login(api, "admin"), "/admin/example-events"
    real = finished_event(3, 2)
    accounts = len(api.get("/admin/users", headers=admin).json())
    clubs = api.get("/organizations", headers=admin).json()
    assert api.post(path, headers=login(api, "organizer")).status_code == 403
    count = api.post(path, headers=admin).json()["events"]
    assert api.post(path, headers=admin).status_code == 409
    assert api.get(path, headers=admin).json()["events"] == count == len(demo_history.PORTAL) + len(demo_history.INVENTED)
    assert len(api.get("/admin/users", headers=admin).json()) == accounts  # visitors are not listed

    with db.Session(db.engine) as session:
        booked = {}
        for event in session.query(db.Event).filter(db.Event.event_id.in_(demo_history.example_events(session))):
            start, end = event.starts_at + main.JORDAN, event.ends_at + main.JORDAN
            assert start.weekday() not in (4, 5) and start.hour >= 8 and (end.hour, end.minute) <= (17, 0)
            assert (event.status == "completed") == (event.ends_at < main.now())
            for first, last in booked.setdefault(event.venue.name, []):
                assert end <= first or start >= last, event.title  # one event at a time in a venue
            booked[event.venue.name].append((start, end))
            rows = session.query(db.Registration).filter_by(event_id=event.event_id).all()
            seats = [row for row in rows if row.ticket_code]
            assert seats and (not event.capacity or len(seats) <= event.capacity)
            assert event.status == "published" or any(row.checked_in_at for row in rows)
            for row in rows:
                assert row.created_at < main.registration_end(event)
                assert not row.checked_in_at or (row.ticket_code and row.created_at < row.checked_in_at < event.ends_at)

        coming = session.query(db.Event).filter(
            db.Event.event_id.in_(demo_history.example_events(session)),
            db.Event.status == "published").count()

    data = api.get("/insights/report?months=0", headers=admin).json()
    assert data["finished_events"] == count + 1 - coming
    assert api.post(f"{path}/remove", headers=admin).json()["events"] == 0
    assert api.get("/insights/report?months=0", headers=admin).json()["finished_events"] == 1
    assert api.get(f"/events/{real}/insights", headers=admin).json()["confirmed"] == 3
    assert api.get("/organizations", headers=admin).json() == clubs


def test_coming_example_event_ends(api):
    """Nobody scans invented visitors, so the server does it when the event is over."""
    api.post("/admin/example-events", headers=login(api, "admin"))
    with db.Session(db.engine) as session:
        event = session.query(db.Event).filter_by(title="Learn Better: Real Challenges, Smart Strategies").one()
        rows = session.query(db.Registration).filter_by(event_id=event.event_id)
        rows.update({"checked_in_at": None})
        session.query(db.Feedback).filter_by(event_id=event.event_id).delete()
        event.status = "published"
        session.commit()
        demo_history.finish_events(session)
        assert event.status == "completed" and any(row.checked_in_at for row in rows)


def test_only_admin_deletes_an_event(api):
    event_id, student = published_event(api), login(api, "student")
    register(api, event_id, student)
    path = f"/admin/events/{event_id}/delete"
    assert api.post(path, headers=login(api, "organizer")).status_code == 403
    before = len(api.get("/events", headers=student).json())
    assert api.post(path, headers=login(api, "admin")).status_code == 200
    assert len(api.get("/events", headers=student).json()) == before - 1
    assert api.get("/registrations/me", headers=student).json() == []
    news = api.get("/notifications", headers=student).json()
    assert "has been cancelled" in news[0]["message"]
    assert api.post(path, headers=login(api, "admin")).status_code == 404


# ---------------------------------------------------------------- insights and Power BI


def finished_event(people, came=0, days_ago=10, **changes):
    """Write a finished event with registrations directly into the database."""
    start = (main.now() - timedelta(days=days_ago)).replace(hour=9, minute=0)
    values = {"title": "Past event", "category": "Workshop", "capacity": 10, "organization_id": 1,
              "status": "completed", "starts_at": start, "ends_at": start + timedelta(hours=2)}
    with db.Session(db.engine) as session:
        event = db.Event(**{**values, **changes})
        session.add(event)
        session.flush()
        for number in range(people):
            email = f"visitor{number}@eventiq.test"
            person = session.query(db.User).filter_by(email=email).first()
            if person is None:
                person = db.User(name=f"Visitor {number}", email=email, password_hash="no$login")
                session.add(person)
                session.flush()
            session.add(db.Registration(
                event_id=event.event_id, user_id=person.user_id, status="confirmed",
                ticket_code=security.new_ticket_code(), created_at=start - timedelta(days=2),
                checked_in_at=start if number < came else None))
        session.commit()
        return event.event_id


def test_insights_report_without_history(api):
    data = api.get("/insights/report", headers=login(api, "organizer")).json()
    assert data["finished_events"] == 0 and data["findings"] == [] and data["trend"] == []
    assert data["numbers"]["attendance"] is None and data["before"] is None
    assert [event["expected"] for event in data["coming"]] == [None, None]


def test_insights_report_counts(api):
    organizer = login(api, "organizer")
    for days, came in ((5, 8), (6, 8), (7, 8)):
        finished_event(10, came, days)
    finished_event(10, 2, 8, category="Seminar")
    finished_event(10, 2, 9, category="seminar", capacity=30)
    finished_event(10, 10, 40)                      # belongs to the period before
    finished_event(10, 10, 5, organization_id=2)    # another club
    register(api, 1, login(api, "student"))         # a coming workshop

    data = api.get("/insights/report?months=1", headers=organizer).json()
    assert data["numbers"] == {
        "events": 5, "registered": 50, "attended": 28, "attendance": 56, "no_shows": 22,
        "seats_filled": 71, "rating": None, "people": 8, "early": 100}
    assert data["before"]["attendance"] == 100
    assert [(row["name"], row["events"], row["attendance"]) for row in data["categories"]] == [
        ("Workshop", 3, 80), ("Seminar", 2, 20)]
    assert sum(row["value"] for row in data["lead_times"]) == 50
    assert data["lead_times"][1]["value"] == 50     # two days before
    assert sum(cell["events"] for cell in data["times"]) == 5
    assert sum(month["attended"] for month in data["trend"]) == 28
    titles = [finding["title"] for finding in data["findings"]]
    assert "44% of registrations were no-shows" in titles
    assert "Workshop events have the best attendance" in titles
    coming = data["coming"][0]
    assert (coming["registered"], coming["expected"], coming["based_on"]) == (1, 1, "Workshop")

    assert api.get("/insights/report?months=0", headers=organizer).json()["finished_events"] == 6
    assert api.get("/insights/report?months=0", headers=login(api, "admin")).json()["finished_events"] == 7
    assert api.get("/insights/report?months=-1", headers=organizer).status_code == 422


def test_organizers_can_see_the_insights_of_everyone(api):
    organizer, path = login(api, "organizer"), "/insights/report?months=1"
    finished_event(4, 3, title="Ours")
    finished_event(4, 1, 5, organization_id=2, title="Theirs")
    own = api.get(path, headers=organizer).json()
    everyone = api.get(path + "&scope=all", headers=organizer).json()
    assert (own["finished_events"], own["numbers"]["attendance"]) == (1, 75)
    assert (everyone["finished_events"], everyone["numbers"]["attendance"]) == (2, 50)
    assert [(event["title"], event["organization"], event["mine"]) for event in everyone["events"]] == [
        ("Theirs", "Career Club", False), ("Ours", "Technology Club", True)]
    assert "Visitor" not in str(everyone) and "@" not in str(everyone)
    theirs = everyone["events"][0]["id"]
    assert api.get(f"/events/{theirs}/attendees", headers=organizer).status_code == 403
    assert all(event["mine"] for event in api.get(path, headers=login(api, "admin")).json()["events"])
    for name in ("student", "member"):
        assert api.get(path + "&scope=all", headers=login(api, name)).status_code == 403


def test_insights_of_chosen_dates(api):
    organizer = login(api, "organizer")
    finished_event(4, 3, title="Ours")
    everything = api.get("/insights/report?months=0", headers=organizer).json()["finished_events"]
    assert everything == 1

    def read(start, end):
        times = {"start": (datetime.now(timezone.utc) + timedelta(days=start)).isoformat(),
                 "end": (datetime.now(timezone.utc) + timedelta(days=end)).isoformat()}
        return api.get("/insights/report", params=times, headers=organizer)

    assert read(-400, 1).json()["finished_events"] == 1
    assert read(-800, -400).json()["finished_events"] == 0
    assert read(1, -1).status_code == 400


def test_team_accounts(api):
    admin = login(api, "admin")
    clubs = {club["name"]: club["id"] for club in api.get("/organizations", headers=admin).json()}
    api.post("/auth/register", json={"name": "Someone Else", "email": "careem1@gmail.com",
                                     "password": "MyOwn123!"})

    def create(name, headers=admin, ending="9876"):
        return api.post(f"/organizations/{clubs[name]}/team-accounts", json={"ending": ending},
                        headers=headers)

    result = create("Careem").json()
    assert result["password"] == "careem9876"
    assert [row["email"] for row in result["created"]] == [
        "careem_main@gmail.com", "careem_organize@gmail.com", "careem2@gmail.com"]
    assert result["skipped"] == ["careem1@gmail.com"]  # somebody else's account is not touched
    team = api.get(f"/organizations/{clubs['Careem']}/team", headers=admin).json()
    assert len(team) == 3
    assert create("Careem").json()["created"] == []

    answer = api.post("/auth/login", json={"email": "careem_main@gmail.com", "password": "careem9876"})
    main = {"Authorization": "Bearer " + answer.json()["token"]}
    assert api.get(f"/organizations/{clubs['Careem']}/team", headers=main).status_code == 200
    assert create("BLK", headers=main).status_code == 403
    assert create("BLK").json()["password"] == "blkteam9876"
    assert create("BLK", ending="1").status_code == 422

    emails = [row["email"] for name in clubs for row in create(name).json()["created"]]
    assert len(emails) == len(set(emails))
    for name in clubs:  # every organization now has a complete team
        team = api.get(f"/organizations/{clubs[name]}/team", headers=admin).json()
        assert {"leader", "organizer", "scanner"} <= {person["access"] for person in team}, name


def test_admin_sets_a_new_password(api):
    admin = login(api, "admin")
    people = {row["email"]: row["id"] for row in api.get("/admin/users", headers=admin).json()}

    def change(email, password, headers=admin):
        return api.post(f"/admin/users/{people[email]}/password", json={"password": password},
                        headers=headers).status_code

    student = "student@eventiq.test"
    assert change(student, "NewPass99", login(api, "organizer")) == 403
    assert change(student, "short") == 422
    assert change("admin@eventiq.test", "NewPass99") == 409
    assert change(student, "NewPass99") == 200
    for password, status in (("NewPass99", 200), ("Student123!", 401)):
        assert api.post("/auth/login", json={"email": student, "password": password}).status_code == status


def test_insights_use_local_time(api):
    """21:30 UTC on Sunday is already Monday in Jordan."""
    organizer = login(api, "organizer")
    sunday = main.now() - timedelta(days=(main.now().weekday() + 1) % 7 + 7)
    sunday = sunday.replace(hour=21, minute=30)
    finished_event(4, 4, starts_at=sunday, ends_at=sunday + timedelta(hours=1))
    utc = api.get("/insights/report", headers=organizer).json()["times"]
    jordan = api.get("/insights/report?timezone_offset_minutes=180", headers=organizer).json()["times"]
    assert (utc[0]["day"], utc[0]["part"]) == (6, 3) and (jordan[0]["day"], jordan[0]["part"]) == (0, 0)


@pytest.mark.parametrize("hour, part", [(8, 0), (9, 0), (10, 1), (12, 2), (13, 2), (14, 3), (15, 3)])
def test_insights_starting_times(api, hour, part):
    start = (main.now() - timedelta(days=5)).replace(hour=hour, minute=0)
    finished_event(4, 4, starts_at=start, ends_at=start + timedelta(hours=1))
    report = api.get("/insights/report", headers=login(api, "organizer")).json()
    assert report["times"][0]["part"] == part


@pytest.mark.parametrize("name", ["student", "member"])
def test_students_and_ticket_checkers_get_no_report(api, name):
    person = login(api, name)
    assert api.get("/insights/report", headers=person).status_code == 403
    assert api.post("/reports/key", headers=person).status_code == 403


def test_power_bi_tables(api):
    organizer = login(api, "organizer")
    finished_event(3, 2, title="=1+1")
    hidden = finished_event(1, 1, organization_id=2, title="Other club")
    key = api.post("/reports/key", headers=organizer).json()["key"]
    email = "organizer@eventiq.test"

    events = api.get("/reports/events.csv", auth=(email, key))
    assert events.status_code == 200 and events.headers["content-type"].startswith("text/csv")
    assert "'=1+1" in events.text and "Other club" not in events.text
    people = api.get("/reports/registrations.csv", auth=(email, key)).text
    assert len(people.strip().splitlines()) == 4 and "Visitor" not in people and "@" not in people
    assert f",{hidden}," not in people

    assert api.get("/reports/users.csv", auth=(email, key)).status_code == 422
    assert api.get("/reports/events.csv").status_code == 401
    assert api.get("/reports/events.csv", auth=(email, "Organize123!")).status_code == 401
    assert api.get("/reports/events.csv", auth=("student@eventiq.test", key)).status_code == 401
    # The report key is not a login, and a login token is not a report key.
    assert api.get("/auth/me", headers={"Authorization": f"Bearer {key}"}).status_code == 401
    token = organizer["Authorization"].split()[1]
    assert api.get("/reports/events.csv", auth=(email, token)).status_code == 401

    change = {"old_password": "Organize123!", "new_password": "Another123!"}
    assert api.post("/auth/password", json=change, headers=organizer).status_code == 200
    assert api.get("/reports/events.csv", auth=(email, key)).status_code == 401
