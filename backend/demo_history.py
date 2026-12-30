"""Example events, so the app and the Insights page have something to show.

An administrator adds or removes them in the app: Admin > Example events.
PORTAL has real events from the Student Affairs portal of PSUT (December 2026 and January
2027), with the real title, time, seats and number of registrations. The portal does not
name the club, so most clubs are our guess. INVENTED has events that never took place.
Who came, the ratings and all visitors are invented for both lists. The e-mails of the
visitors end with DOMAIN, their accounts are blocked, and an event is an example event if
one of them registered for it.
"""
import random
from datetime import datetime, timedelta

from sqlalchemy import delete, select

from db import (
    Event, Feedback, Membership, Notification, Organization, Registration, User, Venue,
    delete_events, now,
)
from security import new_ticket_code

DOMAIN = "@demo.test"
PEOPLE = 1400
JORDAN = timedelta(hours=3)

ACM, IEEE, DATA = "ACM Club", "IEEE Club", "Data Science Club"
GDG, CYBER = "Google Developers Group on Campus", "Cybersecurity Club"
DART, ENERGY = "DART Entrepreneurial Club", "Association of Energy Engineers Club"
PIONEERS, AFFAIRS = "Business Pioneers Club", "Deanship of Student Affairs"
BLK, ASTROLABE, CAREEM = "BLK", "Astrolabe", "Careem"
BANK_OF_JORDAN, ARAB_BANK = "Bank of Jordan", "Arab Bank"

HALL, SHAMOOT, LAB = "Friendship Auditorium", "Luay Shamoot", "PC Lab"
H205, H305 = "Hall 205", "Hall 305"
ORANGE, PARKING, RSS = "Orange Square", "IT Parking", "RSS Square"

# date, start, end (Jordan), title, category, organization, venue, seats, registered,
# days that registration was open, description. Rooms that are not in the app (307, 341 and
# the meeting rooms) are shown as Hall 205 or Hall 305.
PORTAL = [
    ("2026-12-01", "12:00", "13:00", "حوارية بعنوان (خدمة العلم) بناء الانسان وترسيخ الهوية الوطنية",
     "Seminar", AFFAIRS, SHAMOOT, 74, 73, 8, "A discussion about national service and national identity."),
    ("2026-12-02", "09:54", "12:54", "فعالية تصوير كلية الهندسة",
     "Miscellaneous", AFFAIRS, H205, 12, 12, 2, "A photo session at the engineering faculty."),
    ("2026-12-02", "11:00", "12:00", "معا لمواجهة خطر المخدرات",
     "Seminar", AFFAIRS, HALL, 215, 208, 37, "An awareness lecture about the danger of drugs."),
    ("2026-12-06", "11:00", "12:00", "السيكولوجيا الرقمية: كيف يعيد العالم الرقمي تشكيل سلوكنا Cyberpsychology?",
     "Seminar", AFFAIRS, HALL, 200, 101, 25, "How the digital world changes our behaviour."),
    ("2026-12-06", "12:00", "14:00", "من الوعي بالحقوق الى المشاركة في صناعة القرار",
     "Seminar", AFFAIRS, HALL, 200, 86, 3, "From knowing your rights to taking part in decisions."),
    ("2026-12-09", "11:00", "12:00", "البروتوكول والسلوك الجامعي: فن تمثيل الجامعة وبناء الصورة الايجابية للطالب",
     "Seminar", AFFAIRS, HALL, 200, 86, 6, "Protocol and how to represent the university well."),
    ("2026-12-10", "11:00", "12:00",
     "رسم ملامح مستقبل قطاع الطاقة في الأردن: تحديات سوق الطاقة المستقبلية وفرص الشبكات الذكية "
     "والمسار المهني للمهندسين الشباب",
     "Company talk", ENERGY, H305, 40, 17, 1, "The future of energy in Jordan, smart grids and careers."),
    ("2026-12-10", "11:00", "12:00", "كن انت ... بعيدا عن المثالية على منصات التواصل الاجتماعي",
     "Seminar", AFFAIRS, HALL, 200, 105, 7, "Be yourself, away from perfection on social media."),
    ("2026-12-10", "11:00", "12:00", "Learn Better: Real Challenges, Smart Strategies",
     "Workshop", AFFAIRS, H205, 20, 17, 7, "Common study problems and ways to solve them."),
    ("2026-12-13", "11:00", "12:15", "حقوق الانسان ... واقع وتجربة ملهمة",
     "Cultural", AFFAIRS, HALL, 200, 121, 10, "Human rights: the reality and an inspiring experience."),
    ("2026-12-13", "13:00", "14:15", "Tech Talk: Breaking Into Tech in the AI Era",
     "Company talk", GDG, HALL, 201, 200, 18, "How to start a career in technology."),
    ("2026-12-13", "15:00", "16:15", "محاضرة بعنوان : مقدمة عن AWS",
     "Seminar", ACM, HALL, 200, 88, 6, "An introduction to Amazon Web Services."),
    ("2026-12-14", "09:30", "11:00", "الأمن الوطني خط الدفاع الأول في ظل التحديات المعاصرة",
     "Seminar", AFFAIRS, H205, 37, 37, 4, "National security and the challenges of today."),
    ("2026-12-14", "11:00", "12:45", "فعالية لغتي هويتي",
     "Cultural", AFFAIRS, HALL, 212, 208, 11, "My language is my identity: a day for the Arabic language."),
    ("2026-12-15", "10:00", "11:00",
     "Psychodrama: A Creative Approach to Mental Wellbeing السيكودراما:مدخل ابداعي لتعزيز الصحة النفسية",
     "Seminar", AFFAIRS, HALL, 200, 120, 13, "Theatre methods that support mental health."),
    ("2026-12-15", "10:21", "11:21", "ورشة عمل التشريعات القانونية لاقامات الطلاب الدوليين",
     "Workshop", AFFAIRS, H205, 15, 15, 1, "Residence rules for international students."),
    ("2026-12-15", "11:00", "12:00", "جلسة حوارية ( بناء القدرات وادارة المشاريع)",
     "Company talk", PIONEERS, HALL, 200, 143, 20, "A discussion about skills and project management."),
    ("2026-12-16", "12:30", "13:30", "من فكرة الى انجاز... ابتكار يصنع الفرق",
     "Seminar", AFFAIRS, SHAMOOT, 72, 77, 13, "From an idea to an achievement."),
    ("2026-12-17", "11:00", "12:00", "ورشة فن الحضور",
     "Workshop", AFFAIRS, H305, 20, 20, 1, "A Student Council workshop about presence."),
    ("2026-12-17", "13:00", "14:15", "An Hour With The Founder of DESAISIV",
     "Company talk", DART, HALL, 210, 95, 8, "A conversation with a founder."),
    ("2026-12-20", "11:00", "12:15", "The technology Behind Drones",
     "Seminar", IEEE, HALL, 200, 73, 3, "How drones work."),
    ("2026-12-20", "13:00", "14:00", "Online Internships / Working Online",
     "Company talk", PIONEERS, HALL, 200, 117, 6, "How to find an internship and work online."),
    ("2026-12-20", "14:00", "15:30", "Internship Panel",
     "Company talk", ACM, HALL, 200, 170, 25, "Questions and answers about internships."),
    ("2026-12-22", "11:00", "12:00", "DATA: BEYOND TECH — People. Governance. Business Impact.",
     "Company talk", DATA, HALL, 200, 102, 6, "What data means for people and business."),
    ("2026-12-22", "14:00", "15:20", "how to land your first tech internship-ACM",
     "Company talk", ACM, HALL, 210, 79, 20, "Advice for a first internship in technology."),
    ("2026-12-23", "11:00", "12:00", "جلسة تعريفية حول برنامج تطوير المهارات في تصميم أشباه الموصلات",
     "Seminar", AFFAIRS, HALL, 230, 9, 0.05, "About a training programme in semiconductor design."),
    ("2027-01-03", "14:00", "17:00", "Drones Week",
     "Workshop", IEEE, H305, 40, 19, 12, "A practical afternoon about drones."),
    ("2027-01-05", "14:00", "15:00", "تحدي الثلاثين",
     "Competition", DART, HALL, 200, 22, 7, "The challenge of thirty."),
]
BOOTH = "The company has a booth outside the hall after the lecture"

# The same columns. The seats come from the venue, so this list has None.
INVENTED = [
    ("2026-02-11", "12:00", "14:00", "Build Your First Mobile App", "Workshop", GDG, LAB, None, 47, 8,
     "Make a small app from start to finish. No experience needed."),
    ("2026-02-17", "10:00", "17:00", "Spring Bazaar", "Bazaar", AFFAIRS, ORANGE, None, 268, 9,
     "Students and local shops sell food, gifts and handmade products at 22 booths."),
    ("2026-03-04", "12:00", "13:00", "Introduction to Cloud Services", "Seminar", ACM, SHAMOOT, None, 61, 8,
     "How companies move their systems to the cloud."),
    ("2026-03-29", "10:00", "12:00", "Excel for Business Reports", "Workshop", PIONEERS, LAB, None, 52, 7,
     "Tables, formulas and charts for reports."),
    ("2026-04-07", "12:00", "14:00", "Working in Financial Technology", "Company talk", BANK_OF_JORDAN, HALL, None, 187, 9,
     f"Jobs between banking and technology. {BOOTH}."),
    ("2026-04-14", "10:00", "17:00", "Spring Career Fair", "Career fair", AFFAIRS, PARKING, None, 312, 12,
     "24 companies meet students at their booths and accept CVs for jobs and internships."),
    ("2026-04-22", "12:00", "14:00", "Cybersecurity in Banking", "Company talk", ARAB_BANK, HALL, None, 164, 8,
     f"How a bank protects its customers. {BOOTH}, with free gifts."),
    ("2026-05-05", "09:00", "13:00", "Spring Programming Contest", "Competition", ACM, LAB, None, 50, 10,
     "Teams solve programming problems in four hours."),
    ("2026-07-05", "11:00", "13:00", "SQL in Two Hours", "Workshop", DATA, LAB, None, 49, 6,
     "Read and join tables with simple questions."),
    ("2026-07-07", "11:00", "12:00", "Summer Internships: What to Expect", "Seminar", PIONEERS, SHAMOOT, None, 68, 6,
     "Students who finished an internship share their advice."),
    ("2026-07-12", "10:00", "12:00", "Arduino for Beginners", "Workshop", IEEE, H305, None, 40, 5,
     "Connect a sensor and a light and write the first program."),
    ("2026-07-14", "12:00", "13:00", "Meet the Team at BLK", "Company talk", BLK, SHAMOOT, None, 64, 6,
     "The team talks about its work and answers questions."),
    ("2026-07-21", "10:00", "12:00", "Git and GitHub Basics", "Workshop", GDG, LAB, None, 53, 6,
     "Save, share and combine code with your team."),
    ("2026-07-22", "12:00", "14:00", "Business Model Canvas", "Workshop", DART, H205, None, 33, 5,
     "Describe a business idea on one page."),
    ("2026-07-28", "11:00", "13:00", "Linux Command Line", "Workshop", CYBER, LAB, None, 46, 6,
     "The commands that every security student needs."),
    ("2026-08-02", "10:00", "12:00", "Solar Energy at Home", "Seminar", ENERGY, H305, None, 38, 5,
     "How solar panels work and what they save."),
    ("2026-08-04", "11:00", "13:00", "How Ride Apps Match Drivers and Riders", "Company talk", CAREEM, HALL, None, 176, 7,
     f"Maps, waiting times and data. {BOOTH}."),
    ("2026-08-11", "10:00", "12:00", "Photoshop for Club Posters", "Workshop", AFFAIRS, LAB, None, 48, 6,
     "Design a clear poster for your next event."),
    ("2026-08-13", "12:00", "13:00", "Personal Budgeting for Students", "Company talk", ARAB_BANK, SHAMOOT, None, 49, 5,
     "Simple rules for spending and saving."),
    ("2026-08-18", "11:00", "12:00", "An Hour With Astrolabe", "Company talk", ASTROLABE, SHAMOOT, None, 70, 6,
     "The team presents its work and meets students."),
    ("2026-09-27", "10:00", "12:00", "Prepare for Your First Semester", "Seminar", AFFAIRS, HALL, None, 171, 8,
     "Registration, study plans and student services."),
    ("2026-09-29", "11:00", "13:00", "Club Leaders Meeting", "Club meeting", AFFAIRS, H205, None, 36, 5,
     "The clubs plan their events for the semester."),
    ("2026-10-04", "10:00", "12:00", "Introduction to Competitive Programming", "Workshop", ACM, LAB, None, 55, 6,
     "Rules, tools and the first easy problems."),
    ("2026-10-06", "10:00", "17:00", "Welcome Day", "Social", AFFAIRS, RSS, None, 354, 9,
     "New students meet the clubs of the university at their booths."),
    ("2026-10-12", "12:00", "14:00", "Python for Beginners", "Workshop", DATA, LAB, None, 51, 7,
     "First steps in programming with Python."),
    ("2026-10-13", "11:00", "13:00", "Banking Careers for IT Graduates", "Company talk", BANK_OF_JORDAN, HALL, None, 196, 8,
     f"Departments, salaries and how to apply. {BOOTH} and accepts CVs."),
    ("2026-10-18", "12:00", "14:00", "Design Thinking Workshop", "Workshop", DART, H305, None, 42, 6,
     "Find a problem on campus and build a paper prototype."),
    ("2026-10-20", "12:00", "14:00", "How Telecom Companies Use Data", "Seminar", DATA, HALL, None, 188, 8,
     "Real examples of data analysis in telecom companies."),
    ("2026-10-25", "10:00", "12:00", "CV Writing Clinic", "Workshop", PIONEERS, SHAMOOT, None, 70, 6,
     "Bring your CV and improve it with the career team."),
    ("2026-10-27", "12:00", "13:00", "Android Development with Kotlin", "Workshop", GDG, LAB, None, 56, 7,
     "Build a small Android app together."),
    ("2026-10-28", "14:00", "16:00", "Interview Skills", "Workshop", PIONEERS, H205, None, 37, 6,
     "Practise common interview questions in small groups."),
    ("2026-11-01", "11:00", "13:00", "Capture the Flag for Beginners", "Competition", CYBER, LAB, None, 54, 7,
     "Find hidden answers in small security puzzles."),
    ("2026-11-03", "12:00", "14:00", "Stories of Startup Founders", "Company talk", ASTROLABE, HALL, None, 206, 8,
     "Three founders talk about their first year."),
    ("2026-11-09", "12:00", "14:00", "Dashboards with Power BI", "Workshop", DATA, LAB, None, 57, 7,
     "Build an interactive dashboard from a real table."),
    ("2026-11-10", "10:00", "17:00", "Fall Career Fair", "Career fair", AFFAIRS, PARKING, None, 421, 13,
     "27 companies meet students at their booths and accept CVs for jobs and internships."),
    ("2026-11-15", "11:00", "13:00", "Building Apps for Millions of Users", "Company talk", CAREEM, HALL, None, 214, 8,
     f"How large apps stay fast. {BOOTH}, with student offers."),
    ("2026-11-17", "12:00", "14:00", "Artificial Intelligence in Healthcare", "Seminar", DATA, HALL, None, 209, 8,
     "How hospitals use artificial intelligence, with a live demonstration."),
    ("2026-11-19", "11:00", "12:00", "Energy Saving on Campus", "Seminar", ENERGY, H305, None, 27, 5,
     "Results of an energy check of the university buildings."),
    ("2026-11-22", "10:00", "12:00", "Web Design Basics", "Workshop", GDG, LAB, None, 53, 6,
     "Plan and build a simple web page."),
    ("2026-11-24", "11:00", "13:00", "Meet BLK: Working in a Growing Company", "Company talk", BLK, HALL, None, 183, 7,
     f"What the company looks for in graduates. {BOOTH}."),
    ("2026-11-25", "14:00", "16:00", "Healthy Skin for Students", "Seminar", AFFAIRS, SHAMOOT, None, 52, 6,
     "A pharmacist answers questions."),
    ("2026-11-29", "12:00", "14:00", "Robotics Demonstration", "Exhibition", IEEE, H305, None, 44, 6,
     "Student teams show their robots."),
    ("2026-12-01", "10:00", "17:00", "Winter Bazaar", "Bazaar", AFFAIRS, ORANGE, None, 389, 10,
     "Students and local shops sell food, gifts and winter products at 25 booths."),
    ("2026-12-07", "09:00", "13:00", "Fall Coding Competition", "Competition", ACM, LAB, None, 55, 9,
     "Teams solve programming problems in four hours."),
    ("2026-12-08", "11:00", "13:00", "Digital Banking and Security", "Company talk", ARAB_BANK, HALL, None, 203, 8,
     f"How a bank protects payments on the phone. {BOOTH}, with free gifts."),
    ("2026-12-15", "12:00", "14:00", "Stay Safe Online", "Seminar", CYBER, HALL, None, 192, 8,
     "Passwords, phishing and privacy."),
    ("2026-12-20", "12:00", "14:00", "Flutter Workshop", "Workshop", GDG, LAB, None, 59, 7,
     "Build one app for Android, iPhone and Windows."),
]

# Added to the description, so nobody takes an example for a real registration page.
PORTAL_NOTE = "Example from the PSUT Student Affairs portal. To take part, register on the portal."
INVENTED_NOTE = "This is an example event."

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
    people = [User(name=f"{pick.choice(FIRST_NAMES)} {pick.choice('ABDFHJKMNQRSTZ')}.",
                   email=f"person{number}{DOMAIN}", password_hash="no$login", role="student",
                   blocked=True) for number in range(1, PEOPLE + 1)]
    db.add_all(people)
    db.flush()
    # Some students go to many events and others only to one or two.
    interest = {person.user_id: pick.uniform(0.15, 1) ** 2 for person in people}
    visits = []  # start, end and people of each event: nobody is at two events at once

    for real, rows in ((True, PORTAL), (False, INVENTED)):
        for date, first, last, title, category, club, place, seats, registered, days, text in rows:
            start = datetime.fromisoformat(f"{date}T{first}") - JORDAN  # stored in UTC
            end = datetime.fromisoformat(f"{date}T{last}") - JORDAN
            opened = start - timedelta(days=days)
            while not real and (opened + JORDAN).weekday() not in (6, 1):
                opened -= timedelta(days=1)  # clubs announce on the busy days, Sunday and Tuesday
            event = Event(title=title, category=category, organization_id=clubs[club].organization_id,
                          description=f"{text}\n\n{PORTAL_NOTE if real else INVENTED_NOTE}",
                          status="completed" if end < now() else "published",
                          venue_id=venues[place].venue_id, starts_at=start, ends_at=end,
                          capacity=venues[place].capacity if seats is None else seats)
            db.add(event)
            db.flush()
            busy = {person for begin, finish, group in visits if begin < end and finish > start
                    for person in group}
            free = [person for person in people if person.user_id not in busy]
            visitors = sorted(free, key=lambda p: pick.random() ** (1 / interest[p.user_id]))[-registered:]
            visits.append((start, end, {person.user_id for person in visitors}))
            rows = [Registration(event_id=event.event_id, user_id=person.user_id, status="confirmed",
                                 created_at=registration_time(pick, event, opened)) for person in visitors]
            rows.sort(key=lambda row: row.created_at)
            for number, row in enumerate(rows):
                if event.capacity and number >= event.capacity:
                    row.status = "waitlist"
                else:
                    row.ticket_code = new_ticket_code()
            db.add_all(rows)
            if event.status == "completed":
                add_visits(db, pick, event, rows)
                for row in rows:  # a few of the people who did not come had cancelled
                    if not real and row.ticket_code and not row.checked_in_at and pick.random() < 0.15:
                        row.status = "cancelled"


def registration_time(pick, event, opened):
    """Most people register in the first days, and even faster on Sunday and Tuesday."""
    if event.capacity == 0 and pick.random() < 0.35:  # walked by and registered at the open area
        length = (event.ends_at - event.starts_at).total_seconds() / 60
        return event.starts_at + timedelta(minutes=pick.uniform(5, length - 60))
    first_day = 0.62 if (opened + JORDAN).weekday() in (6, 1) else 0.42
    limit = (min(event.starts_at, now()) - opened).total_seconds() / 86400
    days = pick.choices([pick.uniform(0, 0.4), pick.uniform(0.9, 3), pick.uniform(3, 9)],
                        [first_day, 0.9 - first_day, 0.1])[0]
    return opened + timedelta(days=days if days < limit else pick.uniform(0, limit))


def chance_to_come(event):
    """From the experience of the team: Sunday and Tuesday are the busy days, from 10 to 14."""
    start = event.starts_at + JORDAN
    chance = {6: 0.84, 1: 0.82, 0: 0.72, 2: 0.70, 3: 0.63}[start.weekday()]
    return chance if 10 <= start.hour < 14 else chance - 0.09


def add_visits(db, pick, event, rows):
    """Scan the tickets of the people who came. Some of them give feedback."""
    chance = chance_to_come(event) + pick.uniform(-0.04, 0.04)
    length = (event.ends_at - event.starts_at).total_seconds() / 60
    for row in rows:
        if row.status != "confirmed" or row.checked_in_at:
            continue
        if row.created_at > event.starts_at:  # registered at the open area
            row.checked_in_at = row.created_at + timedelta(minutes=pick.uniform(1, 9))
        elif pick.random() < chance:
            minutes = pick.uniform(0, length - 30) if event.capacity == 0 else pick.triangular(-20, 25, -3)
            row.checked_in_at = max(event.starts_at + timedelta(minutes=minutes),
                                    row.created_at + timedelta(minutes=1))
        if row.checked_in_at and pick.random() < 0.42:
            stars = pick.choices([5, 4, 3, 2, 1], [42, 36, 14, 6, 2])[0]
            comment = pick.choice(COMMENTS[stars]) if pick.random() < 0.3 else ""
            db.add(Feedback(event_id=event.event_id, user_id=row.user_id, rating=stars, comment=comment,
                            created_at=event.ends_at + timedelta(minutes=pick.randint(5, 1500))))


def finish_events(db):
    """The visitors are invented, so nobody scans them. Do it when a coming example has ended."""
    for event in db.scalars(select(Event).where(
            Event.event_id.in_(example_events(db)), Event.status == "published",
            Event.ends_at < now())).all():
        rows = db.scalars(select(Registration).join(User, User.user_id == Registration.user_id).where(
            Registration.event_id == event.event_id, User.email.endswith(DOMAIN))).all()
        add_visits(db, random.Random(event.event_id), event, rows)
        event.status = "completed"
    db.commit()


def remove_history(db):
    """Delete the example events and their invented visitors. Real events stay."""
    delete_events(db, example_events(db))
    people = select(User.user_id).where(User.email.endswith(DOMAIN)).scalar_subquery()
    db.execute(delete(Notification).where(Notification.user_id.in_(people)))
    db.execute(delete(User).where(User.email.endswith(DOMAIN)))
    # Versions before 1.6 added this club only for the examples.
    club = db.scalar(select(Organization).where(Organization.name == "Student Activities"))
    if club and not any(db.scalar(select(table).where(table.organization_id == club.organization_id).limit(1))
                        for table in (Event, Membership)):
        db.delete(club)
