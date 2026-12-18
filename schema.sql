-- Refresh updated_at on every UPDATE.
CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- users
CREATE TABLE users (
  id          SERIAL PRIMARY KEY,
  name        VARCHAR(100) NOT NULL,
  email       VARCHAR(255) NOT NULL UNIQUE,
  password    VARCHAR(255) NOT NULL,               
  role        VARCHAR(20)  NOT NULL DEFAULT 'attendee'
              CHECK (role IN ('attendee', 'organizer')),
  created_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- events
CREATE TABLE events (
  id               SERIAL PRIMARY KEY,
  title            VARCHAR(200)  NOT NULL,          
  description      TEXT          NOT NULL,
  category         VARCHAR(50)   NOT NULL,
  date             TIMESTAMPTZ   NOT NULL,          
  location         VARCHAR(255)  NOT NULL,
  total_seats      INTEGER       NOT NULL CHECK (total_seats > 0),
  available_seats  INTEGER       NOT NULL,          
  price            NUMERIC(10,2) NOT NULL CHECK (price >= 0),
  organizer_id     INTEGER       NOT NULL REFERENCES users (id) ON DELETE RESTRICT,
  created_at       TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
  updated_at       TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
  CONSTRAINT events_available_seats_range
    CHECK (available_seats BETWEEN 0 AND total_seats)
);

-- bookings
CREATE TABLE bookings (
  id              SERIAL PRIMARY KEY,
  event_id        INTEGER       NOT NULL REFERENCES events (id) ON DELETE RESTRICT,
  attendee_id     INTEGER       NOT NULL REFERENCES users (id)  ON DELETE RESTRICT,
  tickets_booked  INTEGER       NOT NULL CHECK (tickets_booked >= 1),
  total_price     NUMERIC(10,2) NOT NULL CHECK (total_price >= 0),
  status          VARCHAR(20)   NOT NULL DEFAULT 'confirmed'
                  CHECK (status IN ('confirmed', 'cancelled')),
  created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

-- Indexes on foreign keys
CREATE INDEX idx_events_organizer_id
  ON events (organizer_id);

CREATE INDEX idx_bookings_event_id
  ON bookings (event_id);

CREATE INDEX idx_bookings_attendee_id
  ON bookings (attendee_id);

-- updated_at triggers
CREATE TRIGGER trg_users_updated_at
  BEFORE UPDATE ON users
  FOR EACH ROW
  EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_events_updated_at
  BEFORE UPDATE ON events
  FOR EACH ROW
  EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_bookings_updated_at
  BEFORE UPDATE ON bookings
  FOR EACH ROW
  EXECUTE FUNCTION set_updated_at();
