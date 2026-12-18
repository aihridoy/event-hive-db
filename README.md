# EventHive Event Booking System

## Project Overview
EventHive is a PostgreSQL database project for an event booking platform.
Organizers publish events, and users book tickets for them. One booking can cover several tickets, a cancellation releases its seats, and every booking stays in the history.

The database answers practical questions for organizers, such as which events have never been booked and how much each popular event has earned.

---

## Design Considerations
- The database has three tables: `users`, `events` and `bookings`.
- Every table has an auto-generated `id` primary key (`SERIAL`) and `created_at` / `updated_at` timestamps that fill in automatically. A trigger refreshes `updated_at` whenever a row changes.
- Roles and booking statuses use `CHECK` constraints instead of ENUM types, so the allowed values are easy to read and change.
- Money is stored as `NUMERIC(10,2)`, so prices and totals always keep exactly two decimal places.
- Event start times use `TIMESTAMPTZ` (date and time with time zone), so a cutoff like `2027-02-01 09:00:00+06` (Dhaka) is compared correctly.
- A booking stores its own `total_price` (tickets × ticket price at the time of booking). A later change to an event's price does not change older bookings.
- Available seats always stay between zero and the event's capacity. A confirmed booking reduces them, a booking with too few seats is rejected, and a cancellation gives the seats back.
- Cancelled bookings are never deleted. Their status changes to `cancelled`, so the booking history stays complete.
- Foreign keys use `ON DELETE RESTRICT`: a user or event that is still referenced by bookings (or a user who still organizes events) cannot be deleted, so no booking ever points to a missing row.
- The foreign key columns are indexed, because every report joins or searches through them.
- Passwords are stored as hashes, never as plain text.

The full schema is in [`schema.sql`](schema.sql).

---

## Database Tables

### Users Table
Stores every account. Both attendees and organizers can book tickets.

Attributes:
- id (Primary Key, auto-generated)
- name (required)
- email (Unique, required)
- password (required, hashed)
- role (attendee or organizer, default attendee)
- created_at, updated_at

---

### Events Table
Stores the events that organizers publish.

Attributes:
- id (Primary Key, auto-generated)
- title (required, not unique because different events can share a title)
- description (required)
- category (required)
- date (start date and time, with time zone)
- location (required)
- total_seats (greater than 0)
- available_seats (between 0 and total_seats; equal to total_seats when the event is created)
- price (0 or more, two decimal places)
- organizer_id (Foreign Key referencing Users)
- created_at, updated_at

---

### Bookings Table
Stores every booking a user makes. It links users and events.

Attributes:
- id (Primary Key, auto-generated)
- event_id (Foreign Key referencing Events)
- attendee_id (Foreign Key referencing Users)
- tickets_booked (at least 1)
- total_price (0 or more, two decimal places, fixed at booking time)
- status (confirmed or cancelled, default confirmed)
- created_at, updated_at

A user can book the same event more than once, so there is no unique rule on (event_id, attendee_id). An organizer can only book tickets for events run by someone else.

---

## Table Relationships

| Relationship | Forward | Reverse | Meaning |
|---|:---:|:---:|---|
| User → Events (organizes) | 1:N | N:1 | An organizer can run zero or more events. Each event has exactly one organizer. |
| User → Bookings (makes) | 1:N | N:1 | A user can make zero or more bookings. Each booking belongs to exactly one user. |
| Event → Bookings (receives) | 1:N | N:1 | An event can have zero or more bookings. Each booking is for exactly one event. |
| Users ↔ Events (attendance) | M:N | M:N | A user can attend many events and an event can have many attendees. The bookings table sits in the middle and holds the extra data: tickets, total price and status. |

The organizer relationship (`events.organizer_id`) is separate from attendance (`bookings.attendee_id`).

---

## ERD
[EventHive ERD on drawSQL](https://drawsql.app/teams/ashraful-islam-hridoy/diagrams/eventhive)

The diagram shows every field with its data type, the primary and foreign keys, the unique, required, default and range rules, and each relationship labelled `1` and `N` at both ends.
