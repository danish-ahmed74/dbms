-- ============================================================
-- RedPulse: Blood Bank Management System
-- Supabase (PostgreSQL) 3NF Normalized Relational Schema
-- ============================================================

-- Drop existing views, tables, and types in reverse dependency order
DROP VIEW IF EXISTS v_donor_eligibility_3nf CASCADE;
DROP VIEW IF EXISTS v_blood_requests_3nf CASCADE;
DROP TABLE IF EXISTS donations CASCADE;
DROP TABLE IF EXISTS blood_requests CASCADE;
DROP TABLE IF EXISTS donors CASCADE;
DROP TABLE IF EXISTS hospitals CASCADE;
DROP TABLE IF EXISTS blood_inventory CASCADE;
DROP TABLE IF EXISTS users CASCADE;
DROP TABLE IF EXISTS administrators CASCADE;
DROP TYPE IF EXISTS request_status CASCADE;

-- 0. Custom Enum for Request Status
CREATE TYPE request_status AS ENUM ('Pending', 'Approved', 'Rejected', 'Fulfilled');

-- 1. ADMINISTRATORS Table (3NF: admin_id -> username, password_hash, created_at)
CREATE TABLE administrators (
    admin_id SERIAL PRIMARY KEY,
    username VARCHAR(50) UNIQUE NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2. USERS Table (3NF: user_id -> full_name, email, phone_no, password_hash, created_at)
CREATE TABLE users (
    user_id SERIAL PRIMARY KEY,
    full_name VARCHAR(100) NOT NULL,
    email VARCHAR(120) UNIQUE NOT NULL,
    phone_no VARCHAR(15) UNIQUE NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 3. BLOOD_INVENTORY Table (3NF: inventory_id -> blood_group, available_units, last_updated)
CREATE TABLE blood_inventory (
    inventory_id SERIAL PRIMARY KEY,
    blood_group VARCHAR(5) UNIQUE NOT NULL,
    available_units INT DEFAULT 0 CHECK (available_units >= 0),
    last_updated TIMESTAMPTZ DEFAULT NOW()
);

-- 4. HOSPITALS Table (3NF: removes transitive/repeating hospital attributes from blood_requests)
CREATE TABLE hospitals (
    hospital_id SERIAL PRIMARY KEY,
    hospital_name VARCHAR(150) UNIQUE NOT NULL,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 5. DONORS Table (3NF: donor_id -> full_name, blood_group, age, gender, contact_no, city, last_donation_date)
CREATE TABLE donors (
    donor_id SERIAL PRIMARY KEY,
    full_name VARCHAR(100) NOT NULL,
    blood_group VARCHAR(5) NOT NULL REFERENCES blood_inventory(blood_group) ON UPDATE CASCADE,
    age INT NOT NULL CHECK (age >= 18 AND age <= 65),
    gender VARCHAR(10) NOT NULL,
    contact_no VARCHAR(15) NOT NULL,
    city VARCHAR(50) NOT NULL,
    last_donation_date DATE NULL,
    registered_at TIMESTAMPTZ DEFAULT NOW()
);

-- 6. DONATIONS Table (3NF: 1:M donation ledger enforcing 1 unit per approved donation)
CREATE TABLE donations (
    donation_id SERIAL PRIMARY KEY,
    donor_id INT NOT NULL REFERENCES donors(donor_id) ON DELETE CASCADE,
    blood_group VARCHAR(5) NOT NULL REFERENCES blood_inventory(blood_group) ON UPDATE CASCADE,
    units_donated INT NOT NULL DEFAULT 1 CHECK (units_donated = 1),
    donation_date DATE NOT NULL DEFAULT CURRENT_DATE,
    approved_by_admin_id INT NULL REFERENCES administrators(admin_id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 7. BLOOD_REQUESTS Table (3NF: references hospitals, blood_inventory, users, and administrators)
CREATE TABLE blood_requests (
    request_id SERIAL PRIMARY KEY,
    patient_name VARCHAR(100) NOT NULL,
    blood_group_needed VARCHAR(5) NOT NULL REFERENCES blood_inventory(blood_group) ON UPDATE CASCADE,
    units_requested INT NOT NULL CHECK (units_requested > 0),
    hospital_id INT NOT NULL REFERENCES hospitals(hospital_id) ON UPDATE CASCADE,
    contact_person VARCHAR(100) NOT NULL,
    contact_no VARCHAR(15) NOT NULL,
    request_date TIMESTAMPTZ DEFAULT NOW(),
    status request_status DEFAULT 'Pending',
    priority VARCHAR(20) DEFAULT 'Normal',
    admin_notes TEXT NULL,
    requested_by_user_id INT NULL REFERENCES users(user_id) ON DELETE SET NULL,
    adjudicated_by_admin_id INT NULL REFERENCES administrators(admin_id) ON DELETE SET NULL
);

-- Indexes for query performance
CREATE INDEX idx_donors_blood_group ON donors(blood_group);
CREATE INDEX idx_donations_donor_date ON donations(donor_id, donation_date DESC);
CREATE INDEX idx_requests_status ON blood_requests(status);
CREATE INDEX idx_requests_hospital ON blood_requests(hospital_id);

-- 3NF Views for Reporting
CREATE OR REPLACE VIEW v_blood_requests_3nf AS
SELECT
    r.request_id,
    r.patient_name,
    r.blood_group_needed,
    r.units_requested,
    h.hospital_id,
    h.hospital_name,
    r.contact_person,
    r.contact_no,
    r.request_date,
    r.status,
    r.priority,
    r.admin_notes,
    r.requested_by_user_id,
    r.adjudicated_by_admin_id
FROM blood_requests r
JOIN hospitals h ON r.hospital_id = h.hospital_id;

CREATE OR REPLACE VIEW v_donor_eligibility_3nf AS
SELECT
    d.donor_id,
    d.full_name,
    d.blood_group,
    d.age,
    d.gender,
    d.contact_no,
    d.city,
    d.last_donation_date,
    CASE
        WHEN d.last_donation_date IS NULL OR (CURRENT_DATE - d.last_donation_date) >= 90 THEN TRUE
        ELSE FALSE
    END AS is_eligible
FROM donors d;

-- Auto-update trigger for last_updated in blood_inventory
CREATE OR REPLACE FUNCTION update_inventory_timestamp()
RETURNS TRIGGER AS $$
BEGIN
    NEW.last_updated = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_update_blood_inventory_timestamp ON blood_inventory;
CREATE TRIGGER trg_update_blood_inventory_timestamp
BEFORE UPDATE ON blood_inventory
FOR EACH ROW
EXECUTE FUNCTION update_inventory_timestamp();

-- Enable Row Level Security (RLS) & Grant Public Access
ALTER TABLE administrators ENABLE ROW LEVEL SECURITY;
ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE blood_inventory ENABLE ROW LEVEL SECURITY;
ALTER TABLE hospitals ENABLE ROW LEVEL SECURITY;
ALTER TABLE donors ENABLE ROW LEVEL SECURITY;
ALTER TABLE donations ENABLE ROW LEVEL SECURITY;
ALTER TABLE blood_requests ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public access to administrators" ON administrators FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "Public access to users" ON users FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "Public access to blood_inventory" ON blood_inventory FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "Public access to hospitals" ON hospitals FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "Public access to donors" ON donors FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "Public access to donations" ON donations FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "Public access to blood_requests" ON blood_requests FOR ALL USING (true) WITH CHECK (true);

GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT ALL ON ALL TABLES IN SCHEMA public TO anon, authenticated;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO anon, authenticated;
GRANT ALL ON ALL ROUTINES IN SCHEMA public TO anon, authenticated;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO anon, authenticated;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO anon, authenticated;

-- ============================================================
-- SEED DATA
-- ============================================================

INSERT INTO administrators (username, password_hash) VALUES 
('admin', '$2b$10$wT8m9V4r2GqPqfO.u1i4yeYnCsmv4jP6XF4rA6CgE6.1w6K8fO8eG'),
('danish', '$2b$10$wT8m9V4r2GqPqfO.u1i4yeYnCsmv4jP6XF4rA6CgE6.1w6K8fO8eG')
ON CONFLICT (username) DO NOTHING;

INSERT INTO blood_inventory (blood_group, available_units) VALUES
('A+', 24), ('A-', 8), ('B+', 32), ('B-', 6), ('AB+', 14), ('AB-', 4), ('O+', 45), ('O-', 9)
ON CONFLICT (blood_group) DO UPDATE SET available_units = EXCLUDED.available_units;

INSERT INTO hospitals (hospital_name) VALUES
('AIIMS Bhopal'),
('Chirayu Medical College'),
('Bansal Hospital'),
('Hamidia Hospital')
ON CONFLICT (hospital_name) DO NOTHING;

INSERT INTO donors (full_name, blood_group, age, gender, contact_no, city, last_donation_date) VALUES
('Rahul Sharma', 'O+', 28, 'Male', '+91 9876543210', 'Bhopal', '2026-08-10'),
('Priya Verma', 'A+', 24, 'Female', '+91 9823456781', 'Indore', '2026-11-05'),
('Amit Patel', 'B+', 34, 'Male', '+91 9812345672', 'Bhopal', '2026-07-15'),
('Sneha Kulkarni', 'AB-', 29, 'Female', '+91 9898765433', 'Jabalpur', '2026-06-20'),
('Mohit Saxena', 'O-', 31, 'Male', '+91 9755512344', 'Gwalior', NULL),
('Ananya Gupta', 'B-', 22, 'Female', '+91 9826098765', 'Bhopal', '2026-10-18'),
('Rohan Malhotra', 'AB+', 27, 'Male', '+91 9988776655', 'Indore', '2026-05-12'),
('Vikram Singh', 'A-', 38, 'Male', '+91 9123456789', 'Ujjain', '2026-08-01');

INSERT INTO donations (donor_id, blood_group, units_donated, donation_date, approved_by_admin_id)
SELECT donor_id, blood_group, 1, last_donation_date, 1
FROM donors
WHERE last_donation_date IS NOT NULL;

INSERT INTO blood_requests (patient_name, blood_group_needed, units_requested, hospital_id, contact_person, contact_no, status, priority, request_date)
VALUES
('Ramesh Chandra', 'O+', 2, (SELECT hospital_id FROM hospitals WHERE hospital_name = 'AIIMS Bhopal'), 'Dr. Alok Sen', '+91 9827011223', 'Pending', 'Emergency', '2026-11-21 10:15:00+05:30'),
('Kavita Joshi', 'B+', 3, (SELECT hospital_id FROM hospitals WHERE hospital_name = 'Chirayu Medical College'), 'Dr. Meena Nair', '+91 9893044556', 'Approved', 'High', '2026-11-20 16:40:00+05:30'),
('Sunil Yadav', 'AB-', 1, (SELECT hospital_id FROM hospitals WHERE hospital_name = 'Bansal Hospital'), 'Sister Neha', '+91 9425088990', 'Fulfilled', 'Normal', '2026-11-19 11:20:00+05:30'),
('Deepak Lodhi', 'O-', 2, (SELECT hospital_id FROM hospitals WHERE hospital_name = 'Hamidia Hospital'), 'Rajesh Lodhi', '+91 9752033445', 'Pending', 'Emergency', '2026-11-21 14:05:00+05:30');
