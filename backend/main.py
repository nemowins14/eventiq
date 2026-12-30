"""EventIQ back end: API routes and business rules.

Sections: 1 Setup   2 Helpers   3 Accounts   4 Events   5 Registrations
          6 Check-in   7 Event work   8 Insights   9 Notifications   10 Clubs and teams
          11 Administration
"""
import asyncio
import os
from contextlib import asynccontextmanager
from datetime import timedelta, timezone
from typing import Literal

from fastapi import Depends, FastAPI, HTTPException, Query, Response
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.security import (
    HTTPAuthorizationCredentials, HTTPBasic, HTTPBasicCredentials, HTTPBearer,
)
from pydantic import AwareDatetime
from sqlalchemy import func, or_, select, update
from sqlalchemy.orm import Session, joinedload

import demo_history
import insights
import schemas
from db import (
    CONNECTIONS, Event, Expense, Feedback, Membership, Notification, Organization,
    Registration, Task, User, Venue, delete_events, engine, get_db, now, setup_database,
)
from security import (
    REPORT_KEY_DAYS, check_password, create_report_key, create_token, hash_password,
    new_ticket_code, read_token, report_key_is_valid,
)

# ================================================================ 1 Setup


@asynccontextmanager
async def lifespan(app):
    app.state.turns = asyncio.Semaphore(CONNECTIONS)  # see wait_for_turn in db.py
    setup_database()
    with Session(engine) as db:
        remove_old_venues(db)
        demo_history.finish_events(db)
    yield


app = FastAPI(title="EventIQ API", lifespan=lifespan)

# Lets a browser preview (such as FlutLab) call the API.
# Before real use, set EVENTIQ_ORIGINS to the exact address of the app.
app.add_middleware(
    CORSMiddleware,
    allow_origins=os.getenv("EVENTIQ_ORIGINS", "*").split(","),
    allow_methods=["*"],
    allow_headers=["*"],
)
app.add_middleware(GZipMiddleware)  # smaller answers arrive faster


@app.get("/health")
def health():
    return {"status": "ok", "service": "eventiq"}


# ================================================================ 2 Helpers

bearer = HTTPBearer(auto_error=False)
BLOCKED = "This account was blocked by an administrator"


def current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer),
    db: Session = Depends(get_db),
):
    """Find the logged-in user from the token. Used by every protected route."""
    user_id = read_token(credentials.credentials) if credentials else None
    user = db.get(User, user_id) if user_id else None
    if user is None:
        raise HTTPException(401, "Please log in")
    if user.blocked:
        raise HTTPException(401, BLOCKED)
    return user


def staff_user(user: User = Depends(current_user)):
    if user.role not in ("organizer", "admin"):
        raise HTTPException(403, "Only organizers can do this")
    return user


def admin_user(user: User = Depends(current_user)):
    if user.role != "admin":
        raise HTTPException(403, "Only administrators can do this")
    return user


def find(db, table, row_id, name):
    row = db.get(table, row_id)
    if row is None:
        raise HTTPException(404, f"{name} not found")
    return row


# What each kind of access allows. A higher number includes the lower ones.
LEVELS = {"scanner": 1, "organizer": 2, "leader": 3, "admin": 4}


def my_clubs(db, user):
    """The clubs of this user and the access in each one, for example {1: "leader"}."""
    rows = db.execute(select(Membership.organization_id, Membership.org_role).where(
        Membership.user_id == user.user_id))
    return {club: access for club, access in rows}


def access_to(db, user, organization_id):
    """The access of this user in one club, or None."""
    return "admin" if user.role == "admin" else my_clubs(db, user).get(organization_id)


def need_access(db, user, organization_id, needed):
    access = access_to(db, user, organization_id)
    if access is None:
        raise HTTPException(403, "This belongs to another organization")
    if LEVELS[access] < LEVELS[needed]:
        raise HTTPException(403, "Your access does not allow this")


def managed_event(db, user, event_id, needed="organizer"):
    """Return the event only if this user has the needed access to it."""
    event = find(db, Event, event_id, "Event")
    need_access(db, user, event.organization_id, needed)
    return event


def managers(db, organization_id):
    """The people who receive news about the events of a club."""
    team = select(Membership.user_id).where(
        Membership.organization_id == organization_id,
        Membership.org_role.in_(["leader", "organizer"]))
    return db.scalars(select(User.user_id).where(
        or_(User.role == "admin", User.user_id.in_(team)))).all()


def count(db, event_id, *conditions):
    return db.scalar(select(func.count()).select_from(Registration).where(
        Registration.event_id == event_id, *conditions))


def confirmed_seats(db, event_id):
    return count(db, event_id, Registration.status == "confirmed")


def is_open_area(event):
    """Bazaars and career fairs in open areas have no seats, so there is no limit."""
    return event.capacity == 0


def registration_end(event):
    """In an open area people can also register while the event is running."""
    return event.ends_at if is_open_area(event) else event.starts_at


def notify(db, user_id, title, message):
    db.add(Notification(user_id=user_id, title=title, message=message))


def to_utc(value):
    return value.astimezone(timezone.utc).replace(tzinfo=None)


def time_text(value):
    """Send times as UTC. The app converts them to local time."""
    return value.isoformat() + "Z" if value else None


# These functions choose which fields are sent to the app.

def user_json(db, user):
    """can_organize is False for people who only check tickets."""
    clubs = my_clubs(db, user).values()
    return {"id": user.user_id, "name": user.name, "email": user.email, "role": user.role,
            "can_organize": user.role == "admin" or any(LEVELS[a] >= 2 for a in clubs)}


def event_json(db, event, registered=None, access=None):
    if registered is None:
        registered = confirmed_seats(db, event.event_id)
    return {
        "id": event.event_id, "title": event.title, "description": event.description,
        "category": event.category, "status": event.status, "capacity": event.capacity,
        "registered": registered, "open_area": is_open_area(event),
        # Version 1.3 of the app does not know open areas. A large number keeps it working.
        "places_left": 9999 if is_open_area(event) else max(event.capacity - registered, 0),
        "starts_at": time_text(event.starts_at), "ends_at": time_text(event.ends_at),
        "venue_id": event.venue_id,
        "venue_name": event.venue.name if event.venue else "Venue to be announced",
        "organization_id": event.organization_id,
        "organization_name": event.organization.name,
        "access": access,
        "registration_open": event.status == "published" and registration_end(event) > now(),
    }


def event_list(db, query, clubs=None):
    """Many events with three database questions in total, not several for each event."""
    events = db.scalars(query.options(
        joinedload(Event.venue), joinedload(Event.organization))).all()
    seats = dict(db.execute(select(Registration.event_id, func.count()).where(
        Registration.status == "confirmed",
        Registration.event_id.in_([event.event_id for event in events]),
    ).group_by(Registration.event_id)).all())
    return [event_json(db, event, seats.get(event.event_id, 0),
                       (clubs or {}).get(event.organization_id)) for event in events]


def registration_json(registration, feedback_given=False):
    event = registration.event
    return {
        "id": registration.registration_id, "status": registration.status,
        "ticket_code": registration.ticket_code,
        "checked_in_at": time_text(registration.checked_in_at),
        "event_id": event.event_id, "event_title": event.title, "event_status": event.status,
        "starts_at": time_text(event.starts_at), "ends_at": time_text(event.ends_at),
        "venue_name": event.venue.name if event.venue else "Venue to be announced",
        "feedback_given": feedback_given,
    }


def task_json(task):
    return {"id": task.task_id, "title": task.title, "assignee": task.assignee, "done": task.done}


def venue_json(venue):
    return {"id": venue.venue_id, "name": venue.name,
            "building": venue.building, "capacity": venue.capacity}


def organization_json(organization, access="admin"):
    return {"id": organization.organization_id, "name": organization.name,
            "description": organization.description, "access": access}


# ================================================================ 3 Accounts


@app.post("/auth/register", status_code=201)
def sign_up(data: schemas.SignUpIn, db: Session = Depends(get_db)):
    if db.scalar(select(User).where(User.email == data.email)):
        raise HTTPException(409, "This e-mail already has an account")
    user = User(name=data.name, email=data.email, password_hash=hash_password(data.password))
    db.add(user)
    db.commit()
    return {"token": create_token(user.user_id), "user": user_json(db, user)}


@app.post("/auth/login")
def log_in(data: schemas.LoginIn, db: Session = Depends(get_db)):
    user = db.scalar(select(User).where(User.email == data.email))
    if user is None or not check_password(data.password, user.password_hash):
        raise HTTPException(401, "Wrong e-mail or password")
    if user.blocked:
        raise HTTPException(403, BLOCKED)
    return {"token": create_token(user.user_id), "user": user_json(db, user)}


@app.get("/auth/me")
def my_account(user: User = Depends(current_user), db: Session = Depends(get_db)):
    return user_json(db, user)


@app.post("/auth/password")
def change_password(data: schemas.NewPasswordIn, user: User = Depends(current_user),
                    db: Session = Depends(get_db)):
    if user.role == "admin" and os.getenv("EVENTIQ_ADMIN_PASSWORD"):
        raise HTTPException(400, "The admin password is changed in the Render dashboard")
    if not check_password(data.old_password, user.password_hash):
        raise HTTPException(400, "The current password is wrong")
    user.password_hash = hash_password(data.new_password)
    db.commit()
    return {"message": "Password changed"}


# ================================================================ 4 Events


JORDAN = timedelta(hours=3)  # Jordan is 3 hours ahead of UTC all year
OPENING_HOUR, CLOSING_HOUR = 8, 17
CLOSED_DAYS = (4, 5)  # Friday and Saturday (0 = Monday)
CATEGORIES = ["Workshop", "Seminar", "Company talk", "Career fair", "Bazaar", "Competition",
              "Exhibition", "Club meeting", "Social", "Cultural", "Sports", "Volunteering",
              "Miscellaneous"]


@app.get("/categories")
def categories(user: User = Depends(current_user)):
    return CATEGORIES


def ends_after_closing(start, end):
    """The university closes at 17:00, so an event must end by then on the same day."""
    midnight = (start + JORDAN).replace(hour=0, minute=0, second=0, microsecond=0)
    return end + JORDAN > midnight + timedelta(hours=CLOSING_HOUR)


def check_event_rules(db, data, event_id=None):
    """Rules for the time and the venue, used when creating and editing."""
    start, end = to_utc(data.starts_at), to_utc(data.ends_at)
    if end <= start:
        raise HTTPException(400, "The event must end after it starts")
    if start <= now():
        raise HTTPException(400, "The event must start in the future")
    old = db.get(Event, event_id) if event_id else None
    same_time = old is not None and (old.starts_at, old.ends_at) == (start, end)
    # Older events at a time that is no longer allowed can still be edited.
    if (start + JORDAN).weekday() in CLOSED_DAYS and not same_time:
        raise HTTPException(400, "The university is closed on Friday and Saturday. Choose another day.")
    if ends_after_closing(start, end) and not same_time:
        raise HTTPException(400, f"The university closes at {CLOSING_HOUR}:00. "
                                 "Choose an earlier time or a shorter event.")
    if data.category not in CATEGORIES and (old is None or old.category != data.category):
        raise HTTPException(400, "Choose a category from the list")
    # The lock stops two events from booking the same venue at the same moment.
    venue = db.get(Venue, data.venue_id, with_for_update=True)
    if venue is None:
        raise HTTPException(404, "Venue not found")
    if venue_conflict(db, venue.venue_id, start, end, event_id):
        raise HTTPException(409, f"{venue.name} is already occupied at this time")
    return start, end, venue


def venue_conflict(db, venue_id, start, end, ignore_event_id=None):
    """Two events clash when each one starts before the other one ends."""
    return db.scalar(select(Event).where(
        Event.venue_id == venue_id,
        Event.status.in_(["pending", "published"]),
        Event.event_id != (ignore_event_id or 0),
        Event.starts_at < end,
        Event.ends_at > start).limit(1)) is not None


@app.get("/events")
def published_events(user: User = Depends(current_user), db: Session = Depends(get_db)):
    return event_list(db, select(Event).where(
        Event.status == "published", Event.ends_at > now()).order_by(Event.starts_at))


@app.get("/events/mine")
def my_events(user: User = Depends(staff_user), db: Session = Depends(get_db)):
    query = select(Event).order_by(Event.starts_at)
    if user.role == "admin":
        return event_list(db, query)
    clubs = my_clubs(db, user)
    return event_list(db, query.where(Event.organization_id.in_(clubs)), clubs)


@app.get("/events/{event_id}")
def one_event(event_id: int, user: User = Depends(current_user), db: Session = Depends(get_db)):
    event = find(db, Event, event_id, "Event")
    access = access_to(db, user, event.organization_id)
    if event.status != "published" and access is None:
        raise HTTPException(404, "Event not found")
    mine = db.scalar(select(Registration).where(
        Registration.event_id == event_id, Registration.user_id == user.user_id,
        Registration.status != "cancelled"))
    return {**event_json(db, event, access=access),
            "my_registration": registration_json(mine) if mine else None}


@app.post("/events", status_code=201)
def create_event(data: schemas.NewEventIn, user: User = Depends(staff_user),
                 db: Session = Depends(get_db)):
    find(db, Organization, data.organization_id, "Organization")
    need_access(db, user, data.organization_id, "organizer")
    start, end, venue = check_event_rules(db, data)
    event = Event(title=data.title, description=data.description, category=data.category,
                  capacity=venue.capacity, venue_id=data.venue_id, starts_at=start, ends_at=end,
                  organization_id=data.organization_id, status="pending")
    db.add(event)
    for admin_id in db.scalars(select(User.user_id).where(User.role == "admin")):
        notify(db, admin_id, "Event to approve", f"{data.title} is waiting for your decision.")
    db.commit()
    return event_json(db, event)


@app.patch("/events/{event_id}")
def edit_event(event_id: int, data: schemas.EventIn, user: User = Depends(staff_user),
               db: Session = Depends(get_db)):
    event = managed_event(db, user, event_id)
    if event.status not in ("pending", "published"):
        raise HTTPException(409, f"A {event.status} event cannot be edited")
    start, end, venue = check_event_rules(db, data, event_id)
    if 0 < venue.capacity < confirmed_seats(db, event_id):
        raise HTTPException(409, f"More people are registered than {venue.name} has seats")

    moved = (event.starts_at, event.ends_at, event.venue_id) != (start, end, data.venue_id)
    event.title, event.description, event.category = data.title, data.description, data.category
    event.capacity, event.venue_id = venue.capacity, data.venue_id
    event.starts_at, event.ends_at = start, end
    fill_free_seats(db, event)  # a larger capacity may help the waiting list
    if moved:
        tell_registered_people(db, event, "Event changed", "has a new time or venue.")
    db.commit()
    db.refresh(event)
    return event_json(db, event)


@app.post("/events/{event_id}/cancel")
def cancel_event(event_id: int, user: User = Depends(staff_user), db: Session = Depends(get_db)):
    event = managed_event(db, user, event_id)
    if event.status not in ("pending", "published"):
        raise HTTPException(409, f"This event is already {event.status}")
    tell_registered_people(db, event, "Event cancelled", "has been cancelled.")
    event.status = "cancelled"
    for registration in active_registrations(db, event_id):
        registration.status = "cancelled"
    db.commit()
    return event_json(db, event)


@app.post("/events/{event_id}/end")
def end_event(event_id: int, user: User = Depends(staff_user), db: Session = Depends(get_db)):
    """Close the event: no more registrations or check-ins. Ask attendees for feedback."""
    event = managed_event(db, user, event_id)
    if event.status != "published":
        raise HTTPException(409, f"This event is {event.status}")
    for registration in active_registrations(db, event_id):
        if registration.checked_in_at:
            notify(db, registration.user_id, "How was the event?",
                   f"{event.title} has ended. Give your feedback in My tickets.")
        elif registration.status == "waitlist":
            registration.status = "cancelled"
    event.status = "completed"
    if event.starts_at < now() < event.ends_at:
        event.ends_at = now()
    db.commit()
    return event_json(db, event)


def active_registrations(db, event_id):
    return db.scalars(select(Registration).where(
        Registration.event_id == event_id, Registration.status != "cancelled")).all()


def tell_registered_people(db, event, title, message):
    for registration in active_registrations(db, event.event_id):
        notify(db, registration.user_id, title, f"{event.title} {message}")


# ================================================================ 5 Registrations


@app.post("/events/{event_id}/register", status_code=201)
def register(event_id: int, user: User = Depends(current_user), db: Session = Depends(get_db)):
    """The whole function is one transaction, so a seat cannot be given twice."""
    # The row locks do the same job on PostgreSQL. SQLite ignores them (see db.py).
    # The first one makes two requests of the same student wait for each other.
    db.scalar(select(User.user_id).where(
        User.user_id == user.user_id).with_for_update(key_share=True))
    event = db.scalar(select(Event).where(Event.event_id == event_id).with_for_update())
    if event is None or event.status != "published" or registration_end(event) <= now():
        raise HTTPException(400, "Registration is not open for this event")

    registration = db.scalar(select(Registration).where(
        Registration.event_id == event_id, Registration.user_id == user.user_id))
    if registration and registration.status != "cancelled":
        raise HTTPException(409, "You are already registered for this event")

    other = event_at_the_same_time(db, user, event)
    if other:
        raise HTTPException(409, f"You are already registered for {other.title} at this time")
    if registration is None:
        registration = Registration(event_id=event_id, user_id=user.user_id)
        registration.event = event

    registration.created_at = now()
    if is_open_area(event) or confirmed_seats(db, event_id) < event.capacity:
        registration.status = "confirmed"
        registration.ticket_code = new_ticket_code()
        notify(db, user.user_id, "Registration confirmed", f"Your ticket for {event.title} is ready.")
    else:
        registration.status = "waitlist"
        registration.ticket_code = None
        notify(db, user.user_id, "Waiting list", f"{event.title} is full. You are on the waiting list.")
    db.add(registration)
    db.commit()
    return registration_json(registration)


def event_at_the_same_time(db, user, event):
    """Another event of this student that overlaps. Waiting lists count too.

    Open areas are left out: people can visit a bazaar before or after a lecture.
    """
    if is_open_area(event):
        return None
    return db.scalar(select(Event).join(Registration).where(
        Registration.user_id == user.user_id,
        Registration.status != "cancelled",
        Event.event_id != event.event_id,
        Event.status == "published",
        Event.capacity > 0,
        Event.starts_at < event.ends_at,
        Event.ends_at > event.starts_at).limit(1))


@app.get("/registrations/me")
def my_registrations(user: User = Depends(current_user), db: Session = Depends(get_db)):
    registrations = db.scalars(select(Registration).join(Event).where(
        Registration.user_id == user.user_id).order_by(Event.starts_at.desc()).options(
        joinedload(Registration.event).joinedload(Event.venue)))
    rated = set(db.scalars(select(Feedback.event_id).where(Feedback.user_id == user.user_id)))
    return [registration_json(registration, registration.event_id in rated)
            for registration in registrations]


@app.post("/registrations/{registration_id}/cancel")
def cancel_registration(registration_id: int, user: User = Depends(current_user),
                        db: Session = Depends(get_db)):
    registration = own_registration(db, user, registration_id)
    if registration.status == "cancelled":
        raise HTTPException(409, "This registration is already cancelled")
    if registration.checked_in_at:
        raise HTTPException(409, "You have already checked in")
    if registration.event.status != "published":
        raise HTTPException(409, "This event has ended")
    event = db.scalar(select(Event).where(
        Event.event_id == registration.event_id).with_for_update())
    registration.status = "cancelled"
    fill_free_seats(db, event)
    db.commit()
    return registration_json(registration)


@app.post("/registrations/{registration_id}/feedback", status_code=201)
def give_feedback(registration_id: int, data: schemas.FeedbackIn,
                  user: User = Depends(current_user), db: Session = Depends(get_db)):
    registration = own_registration(db, user, registration_id)
    if not registration.checked_in_at:
        raise HTTPException(403, "Only people who attended can give feedback")
    if db.scalar(select(Feedback).where(
            Feedback.event_id == registration.event_id, Feedback.user_id == user.user_id)):
        raise HTTPException(409, "You have already given feedback")
    db.add(Feedback(event_id=registration.event_id, user_id=user.user_id,
                    rating=data.rating, comment=data.comment))
    event = registration.event
    for person in managers(db, event.organization_id):
        notify(db, person, "New feedback", f"{event.title} received {data.rating} of 5 stars.")
    db.commit()
    return {"message": "Thank you for your feedback"}


def own_registration(db, user, registration_id):
    registration = find(db, Registration, registration_id, "Registration")
    if registration.user_id != user.user_id:
        raise HTTPException(404, "Registration not found")
    return registration


def fill_free_seats(db, event):
    """Move people from the waiting list to free seats. First come, first served."""
    db.flush()
    if event.status != "published" or registration_end(event) <= now():
        return
    free = None if is_open_area(event) else event.capacity - confirmed_seats(db, event.event_id)
    if free is not None and free <= 0:
        return
    waiting = db.scalars(select(Registration).where(
        Registration.event_id == event.event_id, Registration.status == "waitlist"
    ).order_by(Registration.created_at, Registration.registration_id).limit(free)).all()
    for registration in waiting:
        registration.status = "confirmed"
        registration.ticket_code = new_ticket_code()
        notify(db, registration.user_id, "You have a seat",
               f"A seat is free. Your ticket for {event.title} is ready.")


# ================================================================ 6 Check-in


@app.post("/checkin")
def check_in(data: schemas.CheckInIn, user: User = Depends(staff_user),
             db: Session = Depends(get_db)):
    event = managed_event(db, user, data.event_id, "scanner")
    if event.status != "published":
        raise HTTPException(409, f"Check-in is closed. This event is {event.status}")
    registration = db.scalar(select(Registration).where(
        Registration.ticket_code == data.ticket_code,
        Registration.event_id == data.event_id,
        Registration.status == "confirmed").with_for_update())
    if registration is None:
        raise HTTPException(404, "Invalid ticket for this event")
    if registration.checked_in_at:
        raise HTTPException(409, "This ticket was already used")
    registration.checked_in_at = now()
    registration.scanned_by = user.user_id
    db.commit()
    return {"message": "Checked in", "student_name": registration.user.name}


# ================================================================ 7 Event work


@app.get("/events/{event_id}/attendees")
def attendees(event_id: int, user: User = Depends(staff_user), db: Session = Depends(get_db)):
    managed_event(db, user, event_id, "scanner")
    rows = db.scalars(select(Registration).where(
        Registration.event_id == event_id).order_by(Registration.created_at).options(
        joinedload(Registration.user)))
    return [{"id": row.registration_id, "student_name": row.user.name, "status": row.status,
             "checked_in_at": time_text(row.checked_in_at)} for row in rows]


@app.get("/events/{event_id}/feedback")
def event_feedback(event_id: int, user: User = Depends(staff_user), db: Session = Depends(get_db)):
    """The ratings and comments. Names are left out, so people can be honest."""
    managed_event(db, user, event_id)
    rows = db.scalars(select(Feedback).where(
        Feedback.event_id == event_id).order_by(Feedback.feedback_id.desc()))
    return [{"rating": row.rating, "comment": row.comment,
             "created_at": time_text(row.created_at)} for row in rows]


@app.get("/events/{event_id}/tasks")
def event_tasks(event_id: int, user: User = Depends(staff_user), db: Session = Depends(get_db)):
    managed_event(db, user, event_id)
    return [task_json(task) for task in
            db.scalars(select(Task).where(Task.event_id == event_id).order_by(Task.task_id))]


@app.post("/events/{event_id}/tasks", status_code=201)
def add_task(event_id: int, data: schemas.TaskIn, user: User = Depends(staff_user),
             db: Session = Depends(get_db)):
    managed_event(db, user, event_id)
    task = Task(event_id=event_id, title=data.title, assignee=data.assignee, done=False)
    db.add(task)
    db.commit()
    return task_json(task)


@app.patch("/tasks/{task_id}")
def update_task(task_id: int, data: schemas.TaskUpdateIn, user: User = Depends(staff_user),
                db: Session = Depends(get_db)):
    task = find(db, Task, task_id, "Task")
    managed_event(db, user, task.event_id)
    task.done = data.done
    db.commit()
    return task_json(task)


@app.get("/events/{event_id}/expenses")
def event_expenses(event_id: int, user: User = Depends(staff_user), db: Session = Depends(get_db)):
    managed_event(db, user, event_id)
    rows = db.scalars(select(Expense).where(
        Expense.event_id == event_id).order_by(Expense.expense_id)).all()
    return {"total": round(sum(row.amount for row in rows), 2),
            "items": [{"id": row.expense_id, "title": row.title, "amount": row.amount} for row in rows]}


@app.post("/events/{event_id}/expenses", status_code=201)
def add_expense(event_id: int, data: schemas.ExpenseIn, user: User = Depends(staff_user),
                db: Session = Depends(get_db)):
    managed_event(db, user, event_id)
    expense = Expense(event_id=event_id, title=data.title, amount=round(data.amount, 2))
    db.add(expense)
    db.commit()
    return {"id": expense.expense_id, "title": expense.title, "amount": expense.amount}


# ================================================================ 8 Insights


@app.get("/events/{event_id}/insights")
def event_insights(event_id: int, user: User = Depends(staff_user), db: Session = Depends(get_db)):
    managed_event(db, user, event_id, "scanner")
    confirmed = confirmed_seats(db, event_id)
    checked_in = count(db, event_id, Registration.checked_in_at.is_not(None))
    rating = db.scalar(select(func.avg(Feedback.rating)).where(Feedback.event_id == event_id))
    return {
        "confirmed": confirmed,
        "waitlist": count(db, event_id, Registration.status == "waitlist"),
        "checked_in": checked_in,
        "attendance_rate": round(100 * checked_in / confirmed, 1) if confirmed else 0,
        "average_rating": round(float(rating), 1) if rating else None,
    }


def report_clubs(db, user):
    """The clubs whose statistics this user may see. None means all of them (admin)."""
    if user.role == "admin":
        return None
    clubs = [club for club, access in my_clubs(db, user).items() if LEVELS[access] >= 2]
    if not clubs:
        raise HTTPException(403, "Your access does not allow this")
    return clubs


@app.get("/insights/report")
def insights_report(months: int = Query(6, ge=0, le=60), scope: Literal["mine", "all"] = "mine",
                    start: AwareDatetime | None = None, end: AwareDatetime | None = None,
                    timezone_offset_minutes: int = Query(0, ge=-840, le=840),
                    user: User = Depends(staff_user), db: Session = Depends(get_db)):
    """The Insights page. The calculations are in insights.py.

    The period is start to end. Without them it is the last months, and months=0 means all time.
    With scope=all, organizers learn from the events of every organization. They see
    statistics without names, and can only open the events of their own organizations.
    """
    own = report_clubs(db, user)
    if start and end:
        period = to_utc(start), to_utc(end)
        if not timedelta(0) < period[1] - period[0] <= timedelta(days=3660):
            raise HTTPException(400, "The end must be after the start")
    else:
        period = (now() - timedelta(days=30.4 * months), now()) if months else None
    return insights.report(db, None if scope == "all" else own, period, timezone_offset_minutes, own)


@app.post("/reports/key")
def new_report_key(user: User = Depends(staff_user), db: Session = Depends(get_db)):
    """A read-only key for Power BI, so nobody has to type a real password there."""
    report_clubs(db, user)
    return {"key": create_report_key(user), "days": REPORT_KEY_DAYS}


def report_user(credentials: HTTPBasicCredentials = Depends(HTTPBasic()),
                db: Session = Depends(get_db)):
    """Power BI sends the e-mail and the report key ("Basic" in its login window)."""
    user = db.scalar(select(User).where(User.email == credentials.username.strip().lower()))
    if user is None or user.blocked or not report_key_is_valid(credentials.password, user):
        raise HTTPException(401, "Wrong e-mail or report key", {"WWW-Authenticate": "Basic"})
    return staff_user(user)


@app.get("/reports/{table}.csv")
def report_table(table: Literal["events", "registrations"], user: User = Depends(report_user),
                 db: Session = Depends(get_db)):
    make = insights.events_table if table == "events" else insights.registrations_table
    return Response(make(db, report_clubs(db, user)), media_type="text/csv; charset=utf-8",
                    headers={"Cache-Control": "no-store"})


# The next two are for version 1.2 of the app.

@app.get("/insights/overview")
def overview(user: User = Depends(staff_user), db: Session = Depends(get_db)):
    events = my_events(user, db)
    return {
        "events_total": len(events),
        "published": sum(event["status"] == "published" for event in events),
        "pending": sum(event["status"] == "pending" for event in events),
        "registrations": sum(event["registered"] for event in events),
    }


MIN_PAST_EVENTS = 3


@app.get("/insights/attendance-forecast")
def attendance_forecast(user: User = Depends(staff_user), db: Session = Depends(get_db)):
    """Average attendance of past events. This is a simple baseline, not a trained model."""
    events = [event["id"] for event in my_events(user, db)]
    past = db.scalars(select(Event.event_id).where(
        Event.event_id.in_(events),
        or_(Event.status == "completed",
            (Event.status == "published") & (Event.ends_at < now())))).all()
    past = [event_id for event_id in past if confirmed_seats(db, event_id) > 0]
    if len(past) < MIN_PAST_EVENTS:
        return {"available": False, "past_events": len(past),
                "reason": f"At least {MIN_PAST_EVENTS} finished events are needed. "
                          f"There are {len(past)} so far."}
    confirmed = sum(confirmed_seats(db, event_id) for event_id in past)
    attended = sum(count(db, event_id, Registration.checked_in_at.is_not(None)) for event_id in past)
    return {"available": True, "past_events": len(past),
            "baseline_attendance_probability": round(attended / confirmed, 3)}


# ================================================================ 9 Notifications


@app.get("/notifications/count")
def new_notifications(user: User = Depends(current_user), db: Session = Depends(get_db)):
    """The number on the bell in the app."""
    return {"new": db.scalar(select(func.count()).select_from(Notification).where(
        Notification.user_id == user.user_id, Notification.seen.is_(False)))}


@app.post("/notifications/read-all")
def read_all_notifications(user: User = Depends(current_user), db: Session = Depends(get_db)):
    db.execute(update(Notification).where(
        Notification.user_id == user.user_id).values(seen=True))
    db.commit()
    return {"message": "Marked as read"}


@app.get("/notifications")
def notifications(user: User = Depends(current_user), db: Session = Depends(get_db)):
    rows = db.scalars(select(Notification).where(
        Notification.user_id == user.user_id).order_by(Notification.notification_id.desc()).limit(100))
    return [{"id": row.notification_id, "title": row.title, "message": row.message,
             "seen": row.seen, "created_at": time_text(row.created_at)} for row in rows]


@app.post("/notifications/{notification_id}/read")
def read_notification(notification_id: int, user: User = Depends(current_user),
                      db: Session = Depends(get_db)):
    row = find(db, Notification, notification_id, "Notification")
    if row.user_id != user.user_id:
        raise HTTPException(404, "Notification not found")
    row.seen = True
    db.commit()
    return {"message": "Marked as read"}


# ================================================================ 10 Clubs and teams


@app.get("/venues")
def venues(user: User = Depends(current_user), db: Session = Depends(get_db)):
    return [venue_json(venue) for venue in db.scalars(select(Venue).order_by(Venue.name))]


@app.get("/venues/availability")
def venue_availability(starts_at: AwareDatetime, ends_at: AwareDatetime, event_id: int = 0,
                       user: User = Depends(staff_user), db: Session = Depends(get_db)):
    """Every venue, and if it is free at this time. event_id is the event that is being edited."""
    start, end = to_utc(starts_at), to_utc(ends_at)
    midnight = (start + JORDAN).replace(hour=0, minute=0, second=0, microsecond=0) - JORDAN
    opening = max(midnight + timedelta(hours=OPENING_HOUR), now())
    closing = midnight + timedelta(hours=CLOSING_HOUR)
    bookings = db.scalars(select(Event).where(
        Event.status.in_(["pending", "published"]), Event.event_id != event_id,
        Event.starts_at < max(end, closing), Event.ends_at > min(start, midnight),
    ).order_by(Event.starts_at)).all()

    result = []
    for venue in db.scalars(select(Venue).order_by(Venue.capacity.desc(), Venue.name)):
        booked = [event for event in bookings if event.venue_id == venue.venue_id]
        clashes = [event for event in booked if event.starts_at < end and event.ends_at > start]
        result.append({
            **venue_json(venue), "free": not clashes,
            "occupied": [time_range(event.starts_at, event.ends_at) for event in clashes],
            "free_times": [time_range(*gap) for gap in free_gaps(booked, opening, closing)],
        })
    return result


def time_range(start, end):
    return {"starts_at": time_text(start), "ends_at": time_text(end)}


def free_gaps(booked, opening, closing):
    """The times of at least 30 minutes between the bookings of one day."""
    gaps, free_from = [], opening
    for event in booked:
        gaps.append((free_from, min(event.starts_at, closing)))
        free_from = max(free_from, event.ends_at)
    gaps.append((free_from, closing))
    return [(start, end) for start, end in gaps if end - start >= timedelta(minutes=30)]


@app.get("/organizations")
def organizations(user: User = Depends(staff_user), db: Session = Depends(get_db)):
    rows = db.scalars(select(Organization).order_by(Organization.name))
    if user.role == "admin":
        return [organization_json(row) for row in rows]
    clubs = my_clubs(db, user)
    return [organization_json(row, clubs[row.organization_id])
            for row in rows if row.organization_id in clubs]


@app.get("/organizations/{organization_id}/team")
def team(organization_id: int, user: User = Depends(staff_user), db: Session = Depends(get_db)):
    need_access(db, user, organization_id, "leader")
    rows = db.execute(select(User, Membership.org_role).join(
        Membership, Membership.user_id == User.user_id).where(
        Membership.organization_id == organization_id).order_by(User.name))
    return [{"id": person.user_id, "name": person.name, "email": person.email,
             "access": access} for person, access in rows]


@app.post("/organizations/{organization_id}/team", status_code=201)
def add_to_team(organization_id: int, data: schemas.TeamMemberIn,
                user: User = Depends(staff_user), db: Session = Depends(get_db)):
    """Give a person access. If the e-mail has no account yet, create one."""
    club = find(db, Organization, organization_id, "Organization")
    need_access(db, user, organization_id, "leader")
    if data.access == "leader" and user.role != "admin":
        raise HTTPException(403, "Only an administrator can choose a main organizer")

    person = db.scalar(select(User).where(User.email == data.email))
    created = person is None
    if created:
        if len(data.name) < 2 or len(data.password) < 8:
            raise HTTPException(400, "This e-mail is new. Enter a name and a password "
                                     "with at least 8 characters")
        person = User(name=data.name, email=data.email,
                      password_hash=hash_password(data.password), blocked=False)
        db.add(person)
        db.flush()
    if person.role == "admin":
        raise HTTPException(409, "An administrator already has access to everything")

    membership = find_membership(db, person.user_id, organization_id)
    if membership is None:
        membership = Membership(user_id=person.user_id, organization_id=organization_id)
        db.add(membership)
    elif membership.org_role == "leader" and user.role != "admin":
        raise HTTPException(403, "Only an administrator can change a main organizer")
    membership.org_role = data.access
    person.role = "organizer"
    notify(db, person.user_id, "Team access", f"You are now in the team of {club.name}.")
    db.commit()
    return {"id": person.user_id, "name": person.name, "email": person.email,
            "access": data.access, "created": created}


@app.post("/organizations/{organization_id}/team/{user_id}/remove")
def remove_from_team(organization_id: int, user_id: int, user: User = Depends(staff_user),
                     db: Session = Depends(get_db)):
    """The person keeps the account, but can no longer manage this club."""
    need_access(db, user, organization_id, "leader")
    membership = find_membership(db, user_id, organization_id)
    if membership is None:
        raise HTTPException(404, "This person is not in the team")
    if membership.org_role == "leader" and user.role != "admin":
        raise HTTPException(403, "Only an administrator can remove a main organizer")
    db.delete(membership)
    db.flush()
    person = db.get(User, user_id)
    if not my_clubs(db, person):
        person.role = "student"
    db.commit()
    return {"message": "Access removed"}


def find_membership(db, user_id, organization_id):
    return db.scalar(select(Membership).where(
        Membership.user_id == user_id, Membership.organization_id == organization_id))


# ================================================================ 11 Administration


@app.get("/admin/users")
def all_users(admin: User = Depends(admin_user), db: Session = Depends(get_db)):
    """Every account, with the clubs that each person can manage."""
    clubs = {}
    for user_id, club_id, club, access in db.execute(select(
            Membership.user_id, Organization.organization_id, Organization.name,
            Membership.org_role).join(Organization)):
        clubs.setdefault(user_id, []).append({"id": club_id, "name": club, "access": access})
    return [{"id": user.user_id, "name": user.name, "email": user.email, "role": user.role,
             "blocked": user.blocked, "clubs": clubs.get(user.user_id, [])}
            for user in db.scalars(select(User).where(
                User.email.not_like("%" + demo_history.DOMAIN)).order_by(User.email))]


@app.patch("/admin/users/{user_id}")
def block_user(user_id: int, data: schemas.BlockIn, admin: User = Depends(admin_user),
               db: Session = Depends(get_db)):
    """A blocked person is logged out at once and cannot log in again."""
    user = find(db, User, user_id, "Account")
    if user.role == "admin":
        raise HTTPException(409, "An administrator cannot be blocked")
    user.blocked = data.blocked
    db.commit()
    return {"message": "Account blocked" if data.blocked else "Account unblocked"}


@app.post("/admin/users/{user_id}/password")
def set_password(user_id: int, data: schemas.SetPasswordIn, admin: User = Depends(admin_user),
                 db: Session = Depends(get_db)):
    """For people who forgot their password. Nobody can read a password, only replace it."""
    user = find(db, User, user_id, "Account")
    if user.role == "admin":
        raise HTTPException(409, "The password of an administrator cannot be changed here")
    user.password_hash = hash_password(data.password)
    notify(db, user.user_id, "New password", "An administrator changed your password.")
    db.commit()
    return {"message": "Password changed"}


# Short names for the e-mails of the team accounts. Other clubs use their first word.
NICKNAMES = {
    "Data Science Club": "datascience", "Cybersecurity Club": "cyber",
    "Association of Energy Engineers Club": "energy", "Deanship of Student Affairs": "deanship",
    "Bank of Jordan": "bankofjordan", "Arab Bank": "arabbank",
}
TEAM = (("_main", "leader", "Main Organizer"), ("_organize", "organizer", "Organizer"),
        ("1", "scanner", "Ticket Checker 1"), ("2", "scanner", "Ticket Checker 2"))


def nickname(name):
    """For example careem. Very short names get longer, so the password is long enough."""
    word = "".join(filter(str.isalnum, name.split()[0].lower()))
    short = NICKNAMES.get(name, word)
    return short if len(short) >= 4 else short + "team"


@app.post("/organizations/{organization_id}/team-accounts")
def create_team_accounts(organization_id: int, data: schemas.TeamAccountsIn,
                         admin: User = Depends(admin_user), db: Session = Depends(get_db)):
    """Ready accounts for one organization. The password is the short name + the ending.

    An e-mail that already exists is never changed, because it can belong to somebody else.
    """
    club = find(db, Organization, organization_id, "Organization")
    short = nickname(club.name)
    password = short + data.ending
    hashed = None
    has_leader = db.scalar(select(Membership).where(
        Membership.organization_id == organization_id, Membership.org_role == "leader").limit(1))
    created, skipped = [], []
    for ending, access, title in TEAM:
        email = f"{short}{ending}@gmail.com"
        if access == "leader" and has_leader:
            continue
        if db.scalar(select(User).where(User.email == email)):
            skipped.append(email)
            continue
        hashed = hashed or hash_password(password)
        person = User(name=f"{club.name} {title}"[:120], email=email, password_hash=hashed,
                      role="organizer", blocked=False)
        db.add(person)
        db.flush()
        db.add(Membership(user_id=person.user_id, organization_id=organization_id, org_role=access))
        created.append({"email": email, "access": access})
    db.commit()
    return {"organization": club.name, "password": password, "created": created, "skipped": skipped}


@app.post("/admin/events/{event_id}/approve")
def approve_event(event_id: int, admin: User = Depends(admin_user), db: Session = Depends(get_db)):
    return decide(db, event_id, "published", "Event approved", "is now open for registration.")


@app.post("/admin/events/{event_id}/reject")
def reject_event(event_id: int, admin: User = Depends(admin_user), db: Session = Depends(get_db)):
    return decide(db, event_id, "rejected", "Event rejected", "was not approved.")


def decide(db, event_id, status, title, message):
    event = find(db, Event, event_id, "Event")
    if event.status != "pending":
        raise HTTPException(409, f"This event is already {event.status}")
    event.status = status
    for user_id in managers(db, event.organization_id):
        notify(db, user_id, title, f"{event.title} {message}")
    db.commit()
    return event_json(db, event)


@app.post("/admin/events/{event_id}/delete")
def delete_event(event_id: int, admin: User = Depends(admin_user), db: Session = Depends(get_db)):
    """Delete an event for ever, with its registrations, feedback, tasks and expenses."""
    # The lock makes a registration at the same moment wait. Then it finds no event.
    event = db.scalar(select(Event).where(Event.event_id == event_id).with_for_update())
    if event is None:
        raise HTTPException(404, "Event not found")
    if event.status == "published" and event.ends_at > now():
        tell_registered_people(db, event, "Event cancelled", "has been cancelled.")
        db.flush()
    delete_events(db, [event_id])
    db.commit()
    return {"message": "Event deleted"}


@app.post("/admin/venues", status_code=201)
def add_venue(data: schemas.VenueIn, admin: User = Depends(admin_user), db: Session = Depends(get_db)):
    if db.scalar(select(Venue).where(Venue.name == data.name)):
        raise HTTPException(409, "A venue with this name already exists")
    venue = Venue(name=data.name, building=data.building, capacity=data.capacity)
    db.add(venue)
    db.commit()
    return venue_json(venue)


@app.get("/admin/example-events")
def example_events(admin: User = Depends(admin_user), db: Session = Depends(get_db)):
    return {"events": len(demo_history.example_events(db))}


@app.post("/admin/example-events", status_code=201)
def add_example_events(admin: User = Depends(admin_user), db: Session = Depends(get_db)):
    """Example events for a demonstration. See demo_history.py."""
    # The lock makes a second click wait, so the events are not added twice.
    db.scalar(select(User.user_id).where(User.user_id == admin.user_id).with_for_update())
    if demo_history.example_events(db):
        raise HTTPException(409, "The example events are already there")
    demo_history.add_history(db)
    db.commit()
    return {"events": len(demo_history.PORTAL) + len(demo_history.INVENTED)}


@app.post("/admin/example-events/remove")
def remove_example_events(admin: User = Depends(admin_user), db: Session = Depends(get_db)):
    demo_history.remove_history(db)
    db.commit()
    return {"events": 0}


def remove_old_venues(db):
    """Hall A and Lab 1 were invented for version 1.0. Move their events and delete them."""
    halls = {venue.name: venue for venue in db.scalars(select(Venue).where(Venue.capacity > 0))}
    for old_name, new_name in (("Hall A", "Friendship Auditorium"), ("Lab 1", "PC Lab")):
        if old_name not in halls:
            continue
        for event in db.scalars(select(Event).where(Event.venue_id == halls[old_name].venue_id)).all():
            if event.status not in ("pending", "published") or event.ends_at <= now():
                event.venue_id = halls[new_name].venue_id  # finished: the statistics stay the same
                continue
            # A coming event needs a hall that is free and large enough.
            people = confirmed_seats(db, event.event_id)
            hall = next((halls[name] for name in (new_name, "Luay Shamoot", "Friendship Auditorium", "PC Lab")
                         if halls[name].capacity >= people and not venue_conflict(
                             db, halls[name].venue_id, event.starts_at, event.ends_at, event.event_id)), None)
            event.venue_id = hall.venue_id if hall else None
            if hall:
                event.capacity = hall.capacity
                fill_free_seats(db, event)
            db.flush()
        db.flush()
        db.delete(halls[old_name])
    db.commit()


@app.post("/admin/organizations", status_code=201)
def add_organization(data: schemas.OrganizationIn, admin: User = Depends(admin_user),
                     db: Session = Depends(get_db)):
    if db.scalar(select(Organization).where(Organization.name == data.name)):
        raise HTTPException(409, "An organization with this name already exists")
    organization = Organization(name=data.name, description=data.description)
    db.add(organization)
    db.commit()
    return organization_json(organization)


@app.post("/admin/organizers", status_code=201)
def assign_organizer(data: schemas.OrganizerIn, admin: User = Depends(admin_user),
                     db: Session = Depends(get_db)):
    """Used by version 1.0 of the app. Newer versions use the team routes."""
    if db.scalar(select(User).where(User.email == data.email)) is None:
        raise HTTPException(404, "No account uses this e-mail")
    person = schemas.TeamMemberIn(email=data.email, access="leader")
    return add_to_team(data.organization_id, person, admin, db)
