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
import main


@pytest.fixture
def api():
    """A clean database with the demo data for every test."""
    db.Base.metadata.drop_all(db.engine)
    with TestClient(main.app) as client:
        yield client


# ---------------------------------------------------------------- helpers


def login(api, name):
    passwords = {"student": "Student123!", "organizer": "Organize123!", "admin": "Admin123!"}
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
    return {"title": "Test event", "category": "Workshop", "capacity": 20, "venue_id": 1,
            "organization_id": 1, "starts_at": start.isoformat(),
            "ends_at": (start + timedelta(hours=2)).isoformat(), **changes}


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
    answer = api.post("/events", json=event_data(capacity=101), headers=login(api, "organizer"))
    assert answer.status_code == 400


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
    event_id = published_event(api, capacity=1)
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
    changed = api.patch(f"/events/{event_id}", json=event_data(days=4, title="New title"), headers=organizer)
    assert changed.status_code == 200 and changed.json()["title"] == "New title"
    assert api.post(f"/events/{event_id}/cancel", headers=organizer).status_code == 200
    assert api.get("/registrations/me", headers=student).json()[0]["status"] == "cancelled"
    titles = [note["title"] for note in api.get("/notifications", headers=student).json()]
    assert titles == ["Event cancelled", "Event changed", "Registration confirmed"]


def test_insights_and_free_slots(api):
    organizer = login(api, "organizer")
    assert api.get("/insights/overview", headers=organizer).json()["events_total"] == 3
    assert api.get("/insights/attendance-forecast", headers=organizer).json()["available"] is False
    search = {"capacity": 30, "duration_minutes": 90, "preferred_hour": 16, "timezone_offset_minutes": 180}
    slots = api.post("/scheduling/recommendations", json=search, headers=organizer).json()["recommendations"]
    assert len(slots) == 14  # two venues, seven days
    for slot in slots:
        start = datetime.fromisoformat(slot["starts_at"].replace("Z", "+00:00"))
        data = event_data(venue_id=slot["venue_id"], starts_at=start.isoformat(),
                          ends_at=(start + timedelta(minutes=90)).isoformat())
        assert api.post("/events", json=data, headers=organizer).status_code == 201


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
    event_id = published_event(api, capacity=1)
    people = [sign_up(api, f"s{number}") for number in range(20)]
    with ThreadPoolExecutor(20) as pool:
        answers = list(pool.map(lambda person: register(api, event_id, person), people))
    statuses = [answer.json()["status"] for answer in answers]
    assert statuses.count("confirmed") == 1 and statuses.count("waitlist") == 19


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
