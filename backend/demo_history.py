"""Invented past events, so the Insights page has something to show in a demonstration.

An administrator adds or removes them in the app: Admin > Example past events.
The visitors are invented too. Their e-mails end with DOMAIN, their accounts are blocked,
and an event is an example event if one of them registered for it.
"""
import random
from datetime import datetime, timedelta

from sqlalchemy import delete, select

from db import Event, Expense, Feedback, Membership, Notification, Organization, Registration, Task, User, Venue
from security import new_ticket_code

DOMAIN = "@demo.test"
PEOPLE = 900
JORDAN = timedelta(hours=3)

TECH = ("Technology Club", "Workshops and technical talks")
CAREER = ("Career Club", "Career and training events")
ACTIVITIES = ("Student Activities", "Bazaars and social events")
HALL, SHAMOOT, LAB = "Friendship Auditorium", "Luay Shamoot", "PC Lab"
ORANGE, PARKING, RSS = "Orange Square", "IT Parking", "RSS Square"

BOOTH = "The company has a booth outside the hall after the lecture"
# date, start and end hour in Jordan, title, category, club, venue, people who register,
# chance to come, description. Bazaars and career fairs happen once a semester.
HISTORY = [
    ("2026-02-11", 12, 14, "Build Your First Mobile App", "Workshop", TECH, LAB, 41, 0.75,
     "Make a small app from start to finish. No experience needed."),
    ("2026-02-16", 10, 15, "Spring Bazaar", "Bazaar", ACTIVITIES, ORANGE, 228, 0.70,
     "Students and local shops sell food, gifts and handmade products at 22 booths."),
    ("2026-03-04", 12, 13, "Introduction to Cloud Services", "Company talk", TECH, SHAMOOT, 52, 0.62,
     "An engineer explains how companies move their systems to the cloud."),
    ("2026-03-29", 10, 12, "Excel for Business Reports", "Workshop", CAREER, LAB, 47, 0.71,
     "Tables, formulas and charts for reports."),
    ("2026-04-07", 12, 14, "Working in Financial Technology", "Company talk", CAREER, HALL, 131, 0.68,
     f"A payment company presents its work and its jobs. {BOOTH}, with information about training."),
    ("2026-04-15", 10, 16, "Spring Career Fair", "Career fair", CAREER, PARKING, 296, 0.74,
     "24 companies meet students at their booths and accept CVs for jobs and internships."),
    ("2026-04-22", 12, 14, "Cybersecurity in Banking", "Company talk", TECH, HALL, 118, 0.66,
     f"How a bank protects its customers. {BOOTH}, with free gifts."),
    ("2026-05-05", 9, 13, "Spring Programming Contest", "Competition", TECH, LAB, 44, 0.80,
     "Teams solve programming problems in four hours."),
    ("2026-10-06", 11, 14, "Welcome Day", "Social", ACTIVITIES, RSS, 254, 0.72,
     "New students meet the clubs of the university at their booths."),
    ("2026-10-12", 12, 14, "Python for Beginners", "Workshop", TECH, LAB, 63, 0.78,
     "First steps in programming with Python."),
    ("2026-10-20", 12, 14, "How Telecom Companies Use Data", "Company talk", TECH, HALL, 142, 0.71,
     f"Real examples of data analysis. {BOOTH}, with student offers."),
    ("2026-10-25", 10, 12, "CV Writing Clinic", "Workshop", CAREER, SHAMOOT, 58, 0.69,
     "Bring your CV and improve it with the career team."),
    ("2026-10-28", 14, 16, "Interview Skills", "Workshop", CAREER, SHAMOOT, 49, 0.56,
     "Practise common interview questions in small groups."),
    ("2026-11-03", 14, 16, "Stories of Startup Founders", "Company talk", CAREER, HALL, 126, 0.55,
     "Three founders talk about their first year."),
    ("2026-11-09", 12, 14, "Dashboards with Power BI", "Workshop", TECH, LAB, 66, 0.82,
     "Build an interactive dashboard from a real table."),
    ("2026-11-11", 10, 16, "Fall Career Fair", "Career fair", CAREER, PARKING, 338, 0.78,
     "27 companies meet students at their booths and accept CVs for jobs and internships."),
    ("2026-11-17", 12, 14, "Artificial Intelligence in Healthcare", "Company talk", TECH, HALL, 214, 0.76,
     f"How hospitals use artificial intelligence. {BOOTH}, with a live demonstration."),
    ("2026-11-22", 10, 12, "Web Design Basics", "Workshop", TECH, LAB, 45, 0.72,
     "Plan and build a simple web page."),
    ("2026-11-25", 14, 16, "Healthy Skin for Students", "Company talk", ACTIVITIES, HALL, 109, 0.58,
     f"A pharmacist answers questions. {BOOTH}, with free samples and products for sale."),
    ("2026-12-01", 10, 16, "Winter Bazaar", "Bazaar", ACTIVITIES, ORANGE, 287, 0.71,
     "Students and local shops sell food, gifts and winter products at 25 booths."),
    ("2026-12-07", 9, 13, "Fall Coding Competition", "Competition", TECH, LAB, 54, 0.79,
     "Teams solve programming problems in four hours."),
    ("2026-12-09", 12, 14, "Internships at a Software Company", "Company talk", CAREER, HALL, 173, 0.75,
     f"How to apply and what interns do. {BOOTH} and accepts CVs."),
    ("2026-12-15", 12, 14, "Stay Safe Online", "Company talk", TECH, HALL, 121, 0.69,
     f"Passwords, phishing and privacy. {BOOTH}, with free gifts."),
    ("2026-12-20", 12, 14, "Flutter Workshop", "Workshop", TECH, LAB, 59, 0.80,
     "Build one app for Android, iPhone and Windows."),
]

FIRST_NAMES = ("Ahmad Aya Bashar Dana Farah Faris Hala Hamza Hashem Hiba Ibrahim Jana Khaled Laith Lana "
               "Layan Leen Lina Mais Majd Malak Maryam Mohammad Mustafa Nada Noor Omar Qais Raghad "
               "Rama Rand Rashed Saif Salma Sama Sara Tala Tareq Yazan Yousef Zaid Zeina").split()
COMMENTS = {
    5: ["Very useful, thank you", "Please repeat this event", "Great organization", "Learned a lot"],
    4: ["Good event", "Interesting, but a little short", "Well organized", ""],
    3: ["It was okay", "Too crowded", "The sound was not clear at the back"],
    2: ["It started late", "I expected more details"],
    1: ["Not what the description said"],
}


def example_events(db):
    """The IDs of all example events."""
    return set(db.scalars(select(Registration.event_id).join(
        User, User.user_id == Registration.user_id).where(User.email.endswith(DOMAIN))))


def add_history(db):
    pick = random.Random(2026)  # the same data every time
    venues = {venue.name: venue for venue in db.scalars(select(Venue))}
    clubs = {club.name: club for club in db.scalars(select(Organization))}
    for name, description in (TECH, CAREER, ACTIVITIES):
        if name not in clubs:
            clubs[name] = Organization(name=name, description=description)
            db.add(clubs[name])
    people = [User(name=f"{pick.choice(FIRST_NAMES)} {pick.choice('ABDFHJKMNQRSTZ')}.",
                   email=f"person{number}{DOMAIN}", password_hash="no$login", role="student",
                   blocked=True) for number in range(1, PEOPLE + 1)]
    db.add_all(people)
    db.flush()
    # Some students go to many events and others only to one or two.
    interest = {person.user_id: pick.uniform(0.15, 1) ** 2 for person in people}

    for date, first, last, title, category, club, place, registered, chance, description in HISTORY:
        midnight = datetime.fromisoformat(date) - JORDAN  # stored in UTC
        start, end = midnight + timedelta(hours=first), midnight + timedelta(hours=last)
        venue = venues[place]
        event = Event(title=title, category=category, description=description, status="completed",
                      organization_id=clubs[club[0]].organization_id, venue_id=venue.venue_id,
                      capacity=venue.capacity, starts_at=start, ends_at=end)
        db.add(event)
        db.flush()
        visitors = sorted(people, key=lambda p: pick.random() ** (1 / interest[p.user_id]))[-registered:]
        rows = [registration(pick, event, person, chance) for person in visitors]
        give_seats(pick, event, sorted(rows, key=lambda row: row.created_at))
        db.add_all(rows)
        for row in rows:
            if row.checked_in_at and pick.random() < 0.42:
                stars = pick.choices([5, 4, 3, 2, 1], [42, 36, 14, 6, 2])[0]
                comment = pick.choice(COMMENTS[stars]) if pick.random() < 0.3 else ""
                db.add(Feedback(event_id=event.event_id, user_id=row.user_id, rating=stars, comment=comment,
                                created_at=end + timedelta(minutes=pick.randint(5, 1500))))


def registration(pick, event, person, chance):
    """When this person registered and, if the person came, when the ticket was scanned."""
    row = Registration(event_id=event.event_id, user_id=person.user_id, status="confirmed")
    length = (event.ends_at - event.starts_at).total_seconds() / 60
    if event.capacity == 0 and pick.random() < 0.45:  # walked by and registered at the open area
        row.created_at = event.starts_at + timedelta(minutes=pick.uniform(5, length - 30))
        row.checked_in_at = row.created_at + timedelta(minutes=pick.uniform(1, 9))
        return row
    days = pick.choices([pick.uniform(0.05, 1), pick.uniform(1, 3), pick.uniform(3, 8), pick.uniform(8, 14)],
                        [18, 34, 33, 15])[0]
    row.created_at = event.starts_at - timedelta(days=days)
    if pick.random() < chance:
        arrival = pick.uniform(0, length - 30) if event.capacity == 0 else pick.triangular(-20, 25, -3)
        row.checked_in_at = event.starts_at + timedelta(minutes=arrival)
    return row


def give_seats(pick, event, rows):
    """The first people get a ticket. A few of the people who did not come had cancelled."""
    for place, row in enumerate(rows):
        if event.capacity and place >= event.capacity:
            row.status, row.checked_in_at = "waitlist", None
            continue
        row.ticket_code = new_ticket_code()
        if row.checked_in_at is None and pick.random() < 0.15:
            row.status = "cancelled"


def remove_history(db):
    """Delete the example events and their invented visitors. Real events stay."""
    events = example_events(db)
    for table in (Feedback, Registration, Task, Expense):
        db.execute(delete(table).where(table.event_id.in_(events)))
    db.execute(delete(Event).where(Event.event_id.in_(events)))
    people = select(User.user_id).where(User.email.endswith(DOMAIN)).scalar_subquery()
    db.execute(delete(Notification).where(Notification.user_id.in_(people)))
    db.execute(delete(User).where(User.email.endswith(DOMAIN)))
    club = db.scalar(select(Organization).where(Organization.name == ACTIVITIES[0]))
    if club and not any(db.scalar(select(table).where(table.organization_id == club.organization_id).limit(1))
                        for table in (Event, Membership)):
        db.delete(club)
