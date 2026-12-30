"""Database: connection, tables and demonstration data."""
import os
from datetime import datetime, timedelta, timezone
from pathlib import Path

from fastapi import Depends, Request
from sqlalchemy import (
    Boolean, Column, DateTime, Float, ForeignKey, Integer, String,
    UniqueConstraint, create_engine, delete, event as sa_event, inspect, select, text,
)
from sqlalchemy.orm import DeclarativeBase, Session, relationship

from security import check_password, hash_password

# ---------------------------------------------------------------- connection

DATABASE_FILE = Path(__file__).with_name("eventiq.db")
DATABASE_URL = os.getenv("EVENTIQ_DB", f"sqlite:///{DATABASE_FILE}")
# Hosting companies write "postgresql://". SQLAlchemy also needs the driver name.
DATABASE_URL = DATABASE_URL.replace("postgresql://", "postgresql+psycopg://", 1)
IS_SQLITE = DATABASE_URL.startswith("sqlite")

# How many requests may use the database at the same moment. The others wait for their turn.
# This must stay below 40, the number of requests that FastAPI can work on in parallel.
CONNECTIONS = 15

engine = create_engine(
    DATABASE_URL,
    connect_args={"timeout": 30, "check_same_thread": False} if IS_SQLITE else {},
    pool_pre_ping=True,
    pool_size=CONNECTIONS,
)

if IS_SQLITE:

    @sa_event.listens_for(engine, "connect")
    def configure_sqlite(connection, _):
        connection.isolation_level = None  # we start the transactions ourselves
        connection.execute("PRAGMA foreign_keys = ON")

    @sa_event.listens_for(engine, "begin")
    def begin_transaction(connection):
        # IMMEDIATE lets only one request change data at a time. The others wait.
        # This is what prevents two students from taking the same last seat.
        writing = connection.get_execution_options().get("writing", False)
        connection.exec_driver_sql("BEGIN IMMEDIATE" if writing else "BEGIN")


async def wait_for_turn(request: Request):
    """Let only as many requests continue as there are connections.

    Waiting here is free. Without it, many requests at the same moment would block
    each other: some hold a connection and wait for a worker, the others hold a
    worker and wait for a connection.
    """
    async with request.app.state.turns:
        yield


def get_db(request: Request, _=Depends(wait_for_turn)):
    """Give each request one session. If anything fails, nothing is saved."""
    with Session(engine, expire_on_commit=False) as db:
        if request.method != "GET":
            db.connection(execution_options={"writing": True})
        yield db


def now():
    """Current time in UTC. All times in the database are stored in UTC."""
    return datetime.now(timezone.utc).replace(tzinfo=None)


# ---------------------------------------------------------------- tables


class Base(DeclarativeBase):
    pass


class User(Base):
    __tablename__ = "users"
    user_id = Column(Integer, primary_key=True)
    name = Column(String, nullable=False)
    email = Column(String, unique=True, nullable=False)
    password_hash = Column(String, nullable=False)
    role = Column(String, default="student", nullable=False)  # student, organizer, admin
    blocked = Column(Boolean, default=False, nullable=False)
    created_at = Column(DateTime, default=now)


class Organization(Base):
    __tablename__ = "organizations"
    organization_id = Column(Integer, primary_key=True)
    name = Column(String, unique=True, nullable=False)
    description = Column(String, default="")


class Membership(Base):
    """Gives a person access to one club.

    leader:    main organizer, also manages the team
    organizer: creates events and checks tickets
    scanner:   only checks tickets
    """
    __tablename__ = "memberships"
    __table_args__ = (UniqueConstraint("user_id", "organization_id"),)
    membership_id = Column(Integer, primary_key=True)
    user_id = Column(ForeignKey("users.user_id"), nullable=False)
    organization_id = Column(ForeignKey("organizations.organization_id"), nullable=False)
    org_role = Column(String, default="organizer")


class Venue(Base):
    __tablename__ = "venues"
    venue_id = Column(Integer, primary_key=True)
    name = Column(String, unique=True, nullable=False)
    building = Column(String, default="")
    capacity = Column(Integer, nullable=False)  # 0 means an open area without seats


class Event(Base):
    __tablename__ = "events"
    event_id = Column(Integer, primary_key=True)
    organization_id = Column(ForeignKey("organizations.organization_id"), nullable=False)
    venue_id = Column(ForeignKey("venues.venue_id"))
    title = Column(String, nullable=False)
    description = Column(String, default="")
    category = Column(String, default="General")
    starts_at = Column(DateTime, nullable=False)
    ends_at = Column(DateTime, nullable=False)
    capacity = Column(Integer, nullable=False)  # 0 means no seat limit (open area)
    status = Column(String, default="pending", nullable=False)  # pending, published, completed, rejected, cancelled

    organization = relationship(Organization)
    venue = relationship(Venue)


class Registration(Base):
    """One student at one event. It also holds the ticket and the check-in."""
    __tablename__ = "registrations"
    __table_args__ = (UniqueConstraint("event_id", "user_id"),)
    registration_id = Column(Integer, primary_key=True)
    event_id = Column(ForeignKey("events.event_id"), nullable=False)
    user_id = Column(ForeignKey("users.user_id"), nullable=False)
    status = Column(String, nullable=False)  # confirmed, waitlist, cancelled
    ticket_code = Column(String, unique=True)
    created_at = Column(DateTime, default=now)
    checked_in_at = Column(DateTime)
    scanned_by = Column(ForeignKey("users.user_id"))

    event = relationship(Event)
    user = relationship(User, foreign_keys=[user_id])


class Task(Base):
    __tablename__ = "tasks"
    task_id = Column(Integer, primary_key=True)
    event_id = Column(ForeignKey("events.event_id"), nullable=False)
    title = Column(String, nullable=False)
    assignee = Column(String, default="")
    done = Column(Boolean, default=False)


class Expense(Base):
    __tablename__ = "expenses"
    expense_id = Column(Integer, primary_key=True)
    event_id = Column(ForeignKey("events.event_id"), nullable=False)
    title = Column(String, nullable=False)
    amount = Column(Float, nullable=False)


class Feedback(Base):
    __tablename__ = "feedback"
    __table_args__ = (UniqueConstraint("event_id", "user_id"),)
    feedback_id = Column(Integer, primary_key=True)
    event_id = Column(ForeignKey("events.event_id"), nullable=False)
    user_id = Column(ForeignKey("users.user_id"), nullable=False)
    rating = Column(Integer, nullable=False)
    comment = Column(String, default="")
    created_at = Column(DateTime, default=now)


class Notification(Base):
    __tablename__ = "notifications"
    notification_id = Column(Integer, primary_key=True)
    user_id = Column(ForeignKey("users.user_id"), nullable=False)
    title = Column(String, nullable=False)
    message = Column(String, nullable=False)
    seen = Column(Boolean, default=False)
    created_at = Column(DateTime, default=now)


# ---------------------------------------------------------------- demo data


# Name, building and seats. Open areas have no seats, so the number is 0.
PSUT_VENUES = [
    ("Friendship Auditorium", "", 200),
    ("Luay Shamoot", "", 70),
    ("PC Lab", "", 50),
    ("Orange Square", "Open area", 0),
    ("IT Parking", "Open area", 0),
    ("RSS Square", "Open area", 0),
    ("Hall 205", "", 40),
    ("Hall 305", "", 40),
]


def add_missing_venues(db):
    """Older databases do not have the real venues of the university yet."""
    names = {name.lower() for name in db.scalars(select(Venue.name))}
    for name, building, capacity in PSUT_VENUES:
        if name.lower() not in names:
            db.add(Venue(name=name, building=building, capacity=capacity))
            db.flush()  # keeps the order of the list
    db.commit()


# Some of the student clubs of PSUT, and companies that visit the university.
ORGANIZATIONS = [
    ("ACM Club", "Programming and problem solving"),
    ("IEEE Club", "Student branch for electrical and electronics engineers"),
    ("Data Science Club", "Data science and artificial intelligence"),
    ("Cybersecurity Club", "Security skills and competitions"),
    ("Google Developers Group on Campus", "Google technologies and career skills"),
    ("DART Entrepreneurial Club", "Entrepreneurship and innovation"),
    ("Association of Energy Engineers Club", "Renewable energy and the environment"),
    ("Business Pioneers Club", "Skills for students of the College of Business"),
    ("Deanship of Student Affairs", "Lectures, awareness, bazaars and student services"),
    ("BLK", "Company"),
    ("Astrolabe", "Company"),
    ("Careem", "Company"),
    ("Bank of Jordan", "Bank"),
    ("Arab Bank", "Bank"),
]


def add_missing_organizations(db):
    names = {name.lower() for name in db.scalars(select(Organization.name))}
    for name, description in ORGANIZATIONS:
        if name.lower() not in names:
            db.add(Organization(name=name, description=description))
            db.flush()  # keeps the order of the list
    db.commit()


def delete_events(db, events):
    """Delete events with everything that belongs to them."""
    for table in (Feedback, Registration, Task, Expense):
        db.execute(delete(table).where(table.event_id.in_(events)))
    db.execute(delete(Event).where(Event.event_id.in_(events)))


def update_admin_password(db, password):
    """If EVENTIQ_ADMIN_PASSWORD was changed, use the new password from now on."""
    admin = db.query(User).filter_by(email="admin@eventiq.test").first()
    if password and admin and not check_password(password, admin.password_hash):
        admin.password_hash = hash_password(password)
        db.commit()


def upgrade_database():
    """Add what is new in version 1.1 to a database that was made by version 1.0."""
    with engine.begin() as connection:
        columns = [column["name"] for column in inspect(connection).get_columns("users")]
        if "blocked" in columns:
            return
        connection.execute(text("ALTER TABLE users ADD COLUMN blocked BOOLEAN NOT NULL DEFAULT FALSE"))
        # The first organizer of each club becomes its main organizer.
        connection.execute(text(
            "UPDATE memberships SET org_role = 'leader' WHERE membership_id IN "
            "(SELECT MIN(membership_id) FROM memberships GROUP BY organization_id)"))


def setup_database():
    """Create the tables. The first time, also add demonstration data.

    On a public server, EVENTIQ_ADMIN_PASSWORD is set. Then only one private
    administrator is created, and the demo accounts do not exist.
    """
    admin_password = os.getenv("EVENTIQ_ADMIN_PASSWORD")
    Base.metadata.create_all(engine)
    upgrade_database()
    with Session(engine) as db:
        add_missing_venues(db)
        if db.query(User).first():
            update_admin_password(db, admin_password)
            add_missing_organizations(db)
            return

        student = User(name="Demo Student", email="student@eventiq.test",
                       password_hash=hash_password("Student123!"))
        organizer = User(name="Demo Organizer", email="organizer@eventiq.test",
                         password_hash=hash_password("Organize123!"), role="organizer")
        member = User(name="Demo Member", email="member@eventiq.test",
                      password_hash=hash_password("Member123!"), role="organizer")
        admin = User(name="Administrator", email="admin@eventiq.test",
                     password_hash=hash_password(admin_password or "Admin123!"), role="admin")
        club = Organization(name="Technology Club", description="Workshops and technical talks")
        career = Organization(name="Career Club", description="Career and training events")
        hall = db.query(Venue).filter_by(name="Friendship Auditorium").one()
        lab = db.query(Venue).filter_by(name="PC Lab").one()
        db.add_all([admin, club, career])
        if not admin_password:
            db.add_all([student, organizer, member])
        db.flush()  # gives every row its ID

        if not admin_password:
            for person, access in ((organizer, "leader"), (member, "scanner")):
                db.add(Membership(user_id=person.user_id, org_role=access,
                                  organization_id=club.organization_id))

        def demo_event(title, category, days, venue, status):
            start = now().replace(hour=9, minute=0, second=0, microsecond=0) + timedelta(days=days)
            while start.weekday() in (4, 5):  # closed on Friday and Saturday
                start += timedelta(days=1)
            return Event(title=title, category=category, venue_id=venue.venue_id,
                         organization_id=club.organization_id, capacity=venue.capacity, status=status,
                         description=f"{title}: a demonstration event.",
                         starts_at=start, ends_at=start + timedelta(hours=2))

        db.add_all([
            demo_event("Introduction to Power BI", "Workshop", 5, lab, "published"),
            demo_event("Cybersecurity Talk", "Seminar", 8, hall, "published"),
            demo_event("Flutter for Beginners", "Workshop", 12, lab, "pending"),
        ])
        add_missing_organizations(db)
