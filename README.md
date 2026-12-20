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
- A booking stores its own `total_price` (tickets × ticket price at the time of booking). A later change to an event's price does not change older bookings, and the reports add up these stored totals.
- A `CHECK` constraint keeps `available_seats` between zero and `total_seats` at all times.
- Cancelling a booking means changing its status to `cancelled`, not deleting the row, so the booking history stays complete.
- Foreign keys use `ON DELETE RESTRICT`: a user or event that is still referenced by bookings (or a user who still organizes events) cannot be deleted, so no booking ever points to a missing row.
- The foreign key columns are indexed, because every report joins or searches through them.
- The `password` column holds a password hash. Hashing is done by the application before saving; the database stores the result.

The full schema is in [`schema.sql`](schema.sql).

---

## Business Rules and Implementation Scope

**Enforced by the schema (`schema.sql`):**
- Primary keys, foreign keys, `UNIQUE` email and `NOT NULL` on every listed field.
- Defaults: `role` = `attendee`, `status` = `confirmed`, `created_at` / `updated_at` = `now()`.
- Valid values and ranges: `role` and `status` values, `total_seats > 0`, `0 ≤ available_seats ≤ total_seats`, `price ≥ 0`, `tickets_booked ≥ 1`, `total_price ≥ 0`.
- `updated_at` is refreshed automatically by a trigger whenever a row changes.

**Documented in the ERD and handled by the booking process (not automated in `schema.sql`):**
- A new event starts with `available_seats` equal to `total_seats`.
- Only users with the `organizer` role organize events, and an organizer cannot book their own event.
- A confirmed booking reduces the event's available seats; a booking is rejected if there are too few seats.
- Cancelling a booking restores its seats and keeps the booking row.
- `total_price` is calculated as tickets × the event's price at the moment of booking.

These rules involve more than one table or depend on the order of operations, so they belong in the booking transaction rather than in single-column constraints. They are not written as triggers here on purpose: the provided sample data already has its seat counts reduced and its historical totals filled in, so triggers that recalculate them would change that data while it is being loaded. The four reports read the stored seat counts, statuses and booking totals, which matches the sample dataset.

---

## Database Tables

### Users Table
Stores every account. Both attendees and organizers can book tickets.

Attributes:
- id (Primary Key, auto-generated)
- name (required)
- email (Unique, required)
- password (required, stores a password hash)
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

---

## queries.sql Explanation

All four queries are in [`queries.sql`](queries.sql), in order, and each one is labelled with a comment (`-- Query 1` to `-- Query 4`).

---

### Query 1: INNER JOIN
Requirement:  
Show every booking with the attendee's name, the event's ID and title, the ticket quantity, the original booking total and the status, ordered by booking ID.

Explanation:  
The bookings table is joined to users through `attendee_id` and to events through `event_id`, both with INNER JOIN.  
Every booking has a valid user and a valid event because of the foreign keys, so no booking is lost by the join.  
There is no status filter, so confirmed and cancelled bookings both appear, and `total_price` is the amount stored at booking time.  
ORDER BY booking ID gives the required order.

---

### Query 2: NOT EXISTS
Requirement:  
Find events that have never received a booking.

Explanation:  
For each event, the inner SELECT looks for any row in bookings that points to it.  
NOT EXISTS keeps the event only when that search finds nothing.  
The inner query does not filter by status, so an event whose only bookings were cancelled still has booking history and is not listed (event 106 in the sample data).

---

### Query 3: WHERE, AND, ORDER BY
Requirement:  
List tech events that still have a free seat and start on or after 1 February 2027 at 09:00 in Dhaka.

Explanation:  
Three conditions are joined with AND: the category is `tech`, `available_seats` is above zero, and the start time is on or after the fixed cutoff `TIMESTAMPTZ '2027-02-01 09:00:00+06'`.  
`>=` includes an event that starts exactly at the cutoff (event 103), and because both sides are time-zone aware, the comparison is correct whatever time zone the server uses.  
A later tech event with no seats left (event 104) is filtered out.  
The result is sorted by start time, then by event ID.

---

### Query 4: WHERE, GROUP BY, HAVING, COUNT, SUM
Requirement:  
For events with more than two confirmed bookings, show the number of confirmed bookings, tickets sold and revenue, highest revenue first.

Explanation:  
WHERE keeps only confirmed bookings before any grouping, so cancelled bookings never count towards bookings, tickets or revenue.  
GROUP BY event ID puts each event's bookings together; grouping by ID (not title) keeps the two "SQL Bootcamp" events (101 and 104) separate.  
COUNT gives the confirmed bookings, SUM of `tickets_booked` gives the tickets sold, and SUM of `total_price` gives the revenue, using the totals stored at booking time.  
HAVING `COUNT(b.id) > 2` then drops groups with two or fewer confirmed bookings (event 102).  
ORDER BY revenue DESC, then event ID ASC, puts 101 before 107 when both earn 3000.00.

---

## Viva Video
[EventHive viva answers (Google Drive folder)](https://drive.google.com/drive/folders/1sHQjyEMR825goMpKQKN1vg7eV7i-PKaS?usp=sharing)

The folder contains four videos, one per question:
1. Primary keys
2. Foreign keys
3. WHERE vs HAVING
4. INNER JOIN vs LEFT JOIN

---

## Conclusion
EventHive shows how an event booking platform can be modelled with three related tables, where keys and constraints keep the stored data valid and the ERD documents the booking rules that sit on top of it. The four queries cover joins, existence checks, filtering and grouped reports, and all of them give the expected results on the sample data.
