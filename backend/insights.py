"""Statistics for the Insights page and the tables for Power BI.

This file only calculates. It never changes data and never returns names or e-mails.
All statistics use finished events, except the list of coming events.
"""
import csv
import hashlib
import hmac
import io
from collections import Counter, defaultdict
from datetime import timedelta

from sqlalchemy import select

from db import Event, Feedback, Organization, Registration, Venue, now
from security import SECRET

MIN_EVENTS = 3  # an average of fewer events says very little
# The university is open until 17:00 and most events end at 16:00, so the day is split like this.
START_TIMES = ("before 10:00", "from 10:00 to 12:00", "from 12:00 to 14:00", "from 14:00")
LEAD_TIMES = (("Same day", 1), ("1-2 days", 3), ("3-7 days", 8), ("Over a week", None))


# ---------------------------------------------------------------- reading the data


def load(db, clubs=None):
    """Events with their registrations and ratings. clubs=None means every club."""
    query = select(Event, Venue.name, Organization.name).outerjoin(
        Venue, Venue.venue_id == Event.venue_id).join(Organization).order_by(Event.starts_at)
    if clubs is not None:
        query = query.where(Event.organization_id.in_(clubs))
    events = {}
    for event, venue, club in db.execute(query):
        events[event.event_id] = {"event": event, "venue": venue or "", "club": club,
                                  "registrations": [], "ratings": {}}
    for row in db.scalars(select(Registration).where(Registration.event_id.in_(events))):
        events[row.event_id]["registrations"].append(row)
    for event_id, user_id, rating in db.execute(select(
            Feedback.event_id, Feedback.user_id, Feedback.rating).where(
            Feedback.event_id.in_(events))):
        events[event_id]["ratings"][user_id] = rating
    return [measure(item) for item in events.values()]


def measure(item):
    """Count everything about one event once."""
    event, rows = item["event"], item["registrations"]
    ended = event.status == "completed" or (event.status == "published" and event.ends_at < now())
    confirmed = [row for row in rows if row.status == "confirmed"]
    return {
        **item,
        "finished": ended,
        "confirmed": confirmed,
        "registered": len(confirmed),
        "attended": sum(row.checked_in_at is not None for row in confirmed),
        # Only a person who had a seat has a ticket code.
        "cancelled": sum(row.status == "cancelled" and row.ticket_code is not None for row in rows),
        "no_seat": sum(row.status != "confirmed" and row.ticket_code is None for row in rows),
    }


# ---------------------------------------------------------------- small helpers


def percent(part, whole):
    return round(100 * part / whole) if whole else None


def total(events, field):
    return sum(event[field] for event in events)


def attendance(events):
    return percent(total(events, "attended"), total(events, "registered"))


def average_rating(events):
    ratings = [rating for event in events for rating in event["ratings"].values()]
    return round(sum(ratings) / len(ratings), 1) if ratings else None


# ---------------------------------------------------------------- the report


def report(db, clubs, period, offset_minutes, own=None):
    """Everything the Insights page shows. period is (start, end), or None for all time.

    clubs are the organizations in the statistics, and own are those that the user manages.
    """
    everything = load(db, clubs)
    offset = timedelta(minutes=offset_minutes)
    finished = [event for event in everything if event["finished"]]
    if period:
        start, end = period
        past = [event for event in finished if start <= event["event"].starts_at < end]
        # The same length of time just before the period, to compare with.
        earlier = start - (end - start)
        before = [event for event in finished if earlier <= event["event"].starts_at < start]
    else:
        past, before = finished, []
    local = {event["event"].event_id: event["event"].starts_at + offset for event in past}

    return {
        "finished_events": len(past),
        "numbers": numbers(past),
        "before": numbers(before) if before else None,
        "findings": findings(past, local),
        "journey": journey(past),
        "trend": trend(past, local),
        "events": [event_row(event, own) for event in reversed(past[-6:])],
        "categories": categories(past),
        "times": times(past, local),
        "lead_times": lead_times(past),
        "ratings": ratings(past),
        "coming": coming(everything, finished, own),
    }


def numbers(events):
    people = {row.user_id for event in events for row in event["confirmed"] if row.checked_in_at}
    registered = total(events, "registered")
    seated = [event for event in events if event["event"].capacity]  # open areas have no seats
    return {
        "events": len(events),
        "registered": registered,
        "attended": total(events, "attended"),
        "attendance": attendance(events),
        "no_shows": registered - total(events, "attended"),
        "seats_filled": percent(total(seated, "registered"), sum(event["event"].capacity for event in seated)),
        "rating": average_rating(events),
        "people": len(people),
        "early": early(events),
    }


def early(events):
    """The share of registrations in the first 3 days after the first one."""
    fast = whole = 0
    for event in events:
        times = sorted(row.created_at for row in event["confirmed"])
        whole += len(times)
        fast += sum(time - times[0] < timedelta(days=3) for time in times)
    return percent(fast, whole)


def journey(events):
    """How many registrations turn into visits and ratings."""
    return [
        {"label": "Registered", "value": total(events, "registered")},
        {"label": "Attended", "value": total(events, "attended")},
        {"label": "Gave feedback", "value": sum(len(event["ratings"]) for event in events)},
    ]


def trend(events, local):
    """Registered and attended for each month, also for months without events."""
    if not events:
        return []
    groups = defaultdict(list)
    for event in events:
        day = local[event["event"].event_id]
        groups[day.year * 12 + day.month - 1].append(event)
    last = max(groups)
    return [{"year": month // 12, "month": month % 12 + 1, "events": len(groups[month]),
             "registered": total(groups[month], "registered"),
             "attended": total(groups[month], "attended")}
            for month in range(max(min(groups), last - 11), last + 1)]


def event_row(event, own):
    return {"id": event["event"].event_id, "title": event["event"].title,
            "capacity": event["event"].capacity, "registered": event["registered"],
            "attended": event["attended"], "rating": average_rating([event]),
            "organization": event["club"], "mine": own is None or event["event"].organization_id in own}


def by_category(events):
    groups = defaultdict(list)
    for event in events:
        groups[event["event"].category.strip().capitalize()].append(event)
    return groups


def categories(events):
    rows = [{"name": name, "events": len(group), "registered": total(group, "registered"),
             "attendance": attendance(group), "rating": average_rating(group)}
            for name, group in by_category(events).items() if total(group, "registered")]
    return sorted(rows, key=lambda row: -row["attendance"])


def slot_of(start):
    return start.weekday(), sum(start.hour >= hour for hour in (10, 12, 14))


def by_time(events, local):
    groups = defaultdict(list)
    for event in events:
        if event["registered"]:
            groups[slot_of(local[event["event"].event_id])].append(event)
    return groups


def times(events, local):
    """Attendance for each weekday (0 = Monday) and starting time (a place in START_TIMES)."""
    return [{"day": day, "part": part, "events": len(group), "attendance": attendance(group)}
            for (day, part), group in sorted(by_time(events, local).items())]


def lead_times(events):
    """How long before the event people registered."""
    result = Counter()
    for event in events:
        for row in event["confirmed"]:
            days = (event["event"].starts_at - row.created_at).total_seconds() / 86400
            result[next(name for name, limit in LEAD_TIMES if limit is None or days < limit)] += 1
    return [{"label": name, "value": result[name]} for name, _ in LEAD_TIMES]


def ratings(events):
    result = Counter(rating for event in events for rating in event["ratings"].values())
    return [{"stars": stars, "value": result[stars]} for stars in (5, 4, 3, 2, 1)]


def coming(everything, finished, own):
    """Coming events and how many people to expect: registrations x past attendance.

    The attendance of the same category is used if it has enough finished events.
    """
    groups = by_category(finished)
    result = []
    for event in everything:
        if event["event"].status != "published" or event["event"].starts_at <= now():
            continue
        name = event["event"].category.strip().capitalize()
        same = groups.get(name, [])
        base = same if len(same) >= MIN_EVENTS else finished if len(finished) >= MIN_EVENTS else []
        rate = attendance(base)
        result.append({
            **event_row(event, own), "starts_at": event["event"].starts_at.isoformat() + "Z",
            "waiting": sum(row.status == "waitlist" for row in event["registrations"]),
            "expected": None if rate is None else round(event["registered"] * rate / 100),
            "based_on": None if rate is None else name if base is same else "all events",
        })
    return result[:5]


# ---------------------------------------------------------------- findings in words


def findings(events, local):
    """The most useful facts, with advice. Small samples are left out."""
    result = []

    def add(kind, title, text):
        result.append({"kind": kind, "title": title, "text": text})

    if len(events) < MIN_EVENTS:
        return result

    rate = attendance(events)
    if rate is not None and rate < 75:
        add("warning", f"{100 - rate}% of registrations were no-shows",
            "Send a reminder in the club group the day before, and ask people who cannot come "
            "to cancel, so someone else gets the seat.")
    elif rate is not None:
        add("good", f"{rate}% of registrations became a visit", "This is a reliable audience.")

    kinds = {name: group for name, group in by_category(events).items()
             if len(group) >= 2 and total(group, "registered")}
    if len(kinds) >= 2:
        ranked = sorted(kinds, key=lambda name: attendance(kinds[name]))
        low, high = ranked[0], ranked[-1]
        if attendance(kinds[high]) - attendance(kinds[low]) >= 10:
            add("good", f"{high} events have the best attendance",
                f"{attendance(kinds[high])}% came, compared with "
                f"{attendance(kinds[low])}% for {low} events.")

    slots = {slot: group for slot, group in by_time(events, local).items() if len(group) >= 2}
    if len(slots) >= 2:
        best = max(slots, key=lambda slot: attendance(slots[slot]))
        days = ("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday")
        add("time", f"{days[best[0]]} {START_TIMES[best[1]]} had the best attendance",
            f"{attendance(slots[best])}% came to the {len(slots[best])} events that started at this time.")

    full = [event for event in events if event["no_seat"]]
    if full:
        add("warning", f"{total(full, 'no_seat')} registrations did not get a seat",
            f"{len(full)} {'event was' if len(full) == 1 else 'events were'} full. "
            "Choose a larger venue for this kind of event.")

    registered = total(events, "registered")
    late = sum(row["value"] for row in lead_times(events)[:2])
    if registered and late / registered >= 0.4:
        add("time", f"{percent(late, registered)}% register in the last 3 days",
            "Share the event again in the last days before it starts.")

    fast = early(events)
    if fast is not None and fast >= 70:
        add("time", f"{fast}% register in the first 3 days",
            "Seats go quickly after an event is announced. Announce it on a busy day, "
            "when most students are at the university.")
    return result[:5]


# ---------------------------------------------------------------- tables for Power BI


def person_number(user_id):
    """The same person always gets the same number, but nobody can find out who it is."""
    return hmac.new(SECRET.encode(), f"person-{user_id}".encode(), hashlib.sha256).hexdigest()[:12]


def safe(text):
    """A text that starts like a formula could run in Excel, so it gets a ' in front."""
    return "'" + text if text[:1] in ("=", "+", "-", "@", "\t", "\r") else text


def csv_text(header, rows):
    file = io.StringIO()
    writer = csv.writer(file, lineterminator="\n")
    writer.writerow(header)
    writer.writerows(rows)
    return file.getvalue()


def events_table(db, clubs):
    header = ["event_id", "title", "category", "organization", "venue", "status", "starts_at",
              "ends_at", "capacity", "registered", "attended", "cancelled", "no_seat", "is_finished"]
    return csv_text(header, [[
        item["event"].event_id, safe(item["event"].title), safe(item["event"].category),
        safe(item["club"]), safe(item["venue"]), item["event"].status,
        item["event"].starts_at.isoformat(), item["event"].ends_at.isoformat(),
        item["event"].capacity, item["registered"], item["attended"], item["cancelled"],
        item["no_seat"], int(item["finished"]),
    ] for item in load(db, clubs)])


def registrations_table(db, clubs):
    header = ["registration_id", "event_id", "person", "status", "registered_at",
              "checked_in_at", "attended", "rating"]
    return csv_text(header, [[
        row.registration_id, row.event_id, person_number(row.user_id), row.status,
        row.created_at.isoformat(timespec="seconds"),
        row.checked_in_at.isoformat(timespec="seconds") if row.checked_in_at else "",
        int(row.checked_in_at is not None), item["ratings"].get(row.user_id, ""),
    ] for item in load(db, clubs) for row in item["registrations"]])
