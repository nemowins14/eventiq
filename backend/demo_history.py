"""Adds invented finished events, so the Insights page has something to show.

Run it once, from the backend folder: python demo_history.py
It works only with the local demo database, never with the online server.
"""
import os
import random
import sys
from datetime import timedelta

from sqlalchemy.orm import Session

from db import (
    IS_SQLITE, Event, Feedback, Organization, Registration, User, Venue, engine, now, setup_database,
)
from security import new_ticket_code

MARK = "Invented demonstration data."
# title, category, weeks ago, weekday (0 = Monday, 6 = Sunday), hour in Jordan, room, capacity,
# people who register, chance to come. Every event takes 2 hours and ends before 17:00.
HISTORY = [
    ("Web Design Basics", "Workshop", 24, 1, 12, 1, 30, 22, 0.82),
    ("Data Careers Panel", "Seminar", 22, 6, 10, 0, 80, 46, 0.61),
    ("Python Bootcamp", "Workshop", 20, 1, 12, 1, 30, 34, 0.90),
    ("Welcome Day", "Social", 18, 6, 14, 0, 90, 58, 0.55),
    ("Cloud Computing Talk", "Seminar", 16, 2, 10, 0, 70, 38, 0.63),
    ("Excel for Projects", "Workshop", 14, 3, 12, 1, 25, 29, 0.88),
    ("Hackathon Warm-up", "Competition", 12, 0, 13, 1, 30, 26, 0.77),
    ("Board Games Day", "Social", 10, 3, 14, 0, 60, 49, 0.51),
    ("UX Research Workshop", "Workshop", 8, 1, 12, 1, 30, 36, 0.93),
    ("Startup Stories", "Seminar", 6, 6, 10, 0, 80, 41, 0.68),
    ("Coding Competition", "Competition", 4, 0, 9, 0, 60, 45, 0.84),
    ("AI Tools Workshop", "Workshop", 2, 2, 12, 1, 30, 39, 0.90),
    ("Alumni Meet-up", "Social", 1, 3, 14, 0, 70, 52, 0.62),
]


def add_history(db):
    pick = random.Random(2026)  # the same data every time
    club = db.query(Organization).filter_by(name="Technology Club").one()
    rooms = db.query(Venue).order_by(Venue.venue_id).limit(2).all()
    people = [User(name=f"Test Person {number}", email=f"person{number}@demo.test",
                   password_hash="no$login", role="student", blocked=True) for number in range(1, 91)]
    db.add_all(people)
    db.flush()
    today = now().replace(minute=0, second=0, microsecond=0)
    monday = today - timedelta(days=today.weekday())
    for title, category, weeks, weekday, hour, room, capacity, interested, chance in HISTORY:
        start = monday - timedelta(weeks=weeks) + timedelta(days=weekday)
        start = start.replace(hour=hour - 3)  # Jordan is 3 hours ahead of UTC
        event = Event(title=title, category=category, organization_id=club.organization_id,
                      venue_id=rooms[room].venue_id, capacity=capacity, status="completed",
                      description=MARK, starts_at=start, ends_at=start + timedelta(hours=2))
        db.add(event)
        db.flush()
        for seat, person in enumerate(pick.sample(people, interested)):
            has_seat = seat < capacity
            cancelled = has_seat and pick.random() < 0.06
            came = has_seat and not cancelled and pick.random() < chance
            db.add(Registration(
                event_id=event.event_id, user_id=person.user_id,
                status="confirmed" if has_seat and not cancelled else "cancelled",
                ticket_code=new_ticket_code() if has_seat else None,
                created_at=start - timedelta(days=pick.choice([0.2, 1, 1.5, 2, 2, 4, 5, 6, 9, 13])),
                checked_in_at=start + timedelta(minutes=pick.randint(-15, 25)) if came else None))
            if came and pick.random() < 0.55:
                db.add(Feedback(event_id=event.event_id, user_id=person.user_id, comment="",
                                rating=pick.choices([5, 4, 3, 2, 1], [44, 34, 14, 5, 3])[0]))
    for event in db.query(Event).filter_by(status="published"):
        if event.starts_at > now():
            for person in pick.sample(people, min(event.capacity, 24)):
                db.add(Registration(event_id=event.event_id, user_id=person.user_id,
                                    status="confirmed", ticket_code=new_ticket_code()))
    db.commit()


if __name__ == "__main__":
    if not IS_SQLITE or os.getenv("EVENTIQ_ADMIN_PASSWORD"):
        sys.exit("This works only with the local demo database.")
    setup_database()
    with Session(engine) as session:
        if session.query(Event).filter_by(description=MARK).first():
            sys.exit("The demonstration history is already there.")
        add_history(session)
    print(f"Added {len(HISTORY)} invented finished events.")
