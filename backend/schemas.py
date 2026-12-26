"""Validation: the data that each request must contain."""
from typing import Annotated, Literal

from pydantic import AwareDatetime, BaseModel, Field, StringConstraints


def Text(min_length=1, max_length=120):
    """Text without spaces at the ends, with a length limit."""
    return Annotated[str, StringConstraints(
        strip_whitespace=True, min_length=min_length, max_length=max_length)]


class EmailModel(BaseModel):
    email: Annotated[str, StringConstraints(
        strip_whitespace=True, to_lower=True, max_length=200,
        pattern=r"^[^@\s]+@[^@\s]+\.[^@\s]+$")]


class LoginIn(EmailModel):
    password: str = Field(max_length=200)


class SignUpIn(EmailModel):
    name: Text(2)
    password: str = Field(min_length=8, max_length=200)


class NewPasswordIn(BaseModel):
    old_password: str = Field(max_length=200)
    new_password: str = Field(min_length=8, max_length=200)


class EventIn(BaseModel):
    title: Text(4)
    description: Text(0, 2000) = ""
    category: Text(2, 40) = "General"
    capacity: int = Field(ge=0, le=10_000)  # 0 only in an open area
    venue_id: int | None = None
    starts_at: AwareDatetime  # the time zone is required
    ends_at: AwareDatetime


class NewEventIn(EventIn):
    organization_id: int


class CheckInIn(BaseModel):
    event_id: int
    ticket_code: Text(1, 200)


class FeedbackIn(BaseModel):
    rating: int = Field(ge=1, le=5)
    comment: Text(0, 500) = ""


class TaskIn(BaseModel):
    title: Text(2)
    assignee: Text(0) = ""


class TaskUpdateIn(BaseModel):
    done: bool


class ExpenseIn(BaseModel):
    title: Text(2)
    amount: float = Field(gt=0, le=1_000_000)


class VenueIn(BaseModel):
    name: Text(2)
    building: Text(0) = ""
    capacity: int = Field(ge=0, le=10_000)  # 0 means an open area


class OrganizationIn(BaseModel):
    name: Text(2)
    description: Text(0, 500) = ""


class OrganizerIn(EmailModel):
    organization_id: int


class TeamMemberIn(EmailModel):
    """A person for the team. Name and password are needed only for a new account."""
    access: Literal["leader", "organizer", "scanner"]
    name: Text(0) = ""
    password: str = Field(default="", max_length=200)


class BlockIn(BaseModel):
    blocked: bool


class SlotSearchIn(BaseModel):
    capacity: int = Field(ge=1, le=10_000)
    duration_minutes: int = Field(ge=15, le=720)
    preferred_hour: int = Field(ge=0, le=23)
    timezone_offset_minutes: int = Field(default=0, ge=-840, le=840)
