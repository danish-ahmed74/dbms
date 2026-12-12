-- ============================================================
-- RedPulse: Blood Bank Management System
-- MySQL / XAMPP 3NF Normalized Relational Schema
-- ============================================================

CREATE DATABASE IF NOT EXISTS redpulse_db;
USE redpulse_db;

DROP VIEW IF EXISTS v_blood_requests_3nf;
DROP TABLE IF EXISTS donations;
DROP TABLE IF EXISTS blood_requests;
DROP TABLE IF EXISTS donors;
DROP TABLE IF EXISTS hospitals;
DROP TABLE IF EXISTS blood_inventory;
DROP TABLE IF EXISTS users;
DROP TABLE IF EXISTS administrators;

-- 1. ADMINISTRATORS Table (3NF)
CREATE TABLE administrators (
    admin_id INT PRIMARY KEY AUTO_INCREMENT,
    username VARCHAR(50) UNIQUE NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- 2. USERS Table (3NF)
CREATE TABLE users (
    user_id INT PRIMARY KEY AUTO_INCREMENT,
    full_name VARCHAR(100) NOT NULL,
    email VARCHAR(120) UNIQUE NOT NULL,
    phone_no VARCHAR(15) UNIQUE NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- 3. BLOOD_INVENTORY Table (3NF)
CREATE TABLE blood_inventory (
    inventory_id INT PRIMARY KEY AUTO_INCREMENT,
    blood_group VARCHAR(5) UNIQUE NOT NULL,
    available_units INT DEFAULT 0 CHECK (available_units >= 0),
    last_updated TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- 4. HOSPITALS Table (3NF: removes repeating hospital names from blood_requests)
CREATE TABLE hospitals (
    hospital_id INT PRIMARY KEY AUTO_INCREMENT,
    hospital_name VARCHAR(150) UNIQUE NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- 5. DONORS Table (3NF)
CREATE TABLE donors (
    donor_id INT PRIMARY KEY AUTO_INCREMENT,
    full_name VARCHAR(100) NOT NULL,
    blood_group VARCHAR(5) NOT NULL,
    age INT NOT NULL CHECK (age >= 18 AND age <= 65),
    gender VARCHAR(10) NOT NULL,
    contact_no VARCHAR(15) NOT NULL,
    city VARCHAR(50) NOT NULL,
    last_donation_date DATE NULL,
    registered_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_donor_blood_group FOREIGN KEY (blood_group) REFERENCES blood_inventory(blood_group) ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 6. DONATIONS Table (3NF: 1:M donation ledger enforcing 1 unit per approved donation)
CREATE TABLE donations (
    donation_id INT PRIMARY KEY AUTO_INCREMENT,
    donor_id INT NOT NULL,
    blood_group VARCHAR(5) NOT NULL,
    units_donated INT NOT NULL DEFAULT 1 CHECK (units_donated = 1),
    donation_date DATE NOT NULL,
    approved_by_admin_id INT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_donation_donor FOREIGN KEY (donor_id) REFERENCES donors(donor_id) ON DELETE CASCADE,
    CONSTRAINT fk_donation_blood_group FOREIGN KEY (blood_group) REFERENCES blood_inventory(blood_group) ON UPDATE CASCADE,
    CONSTRAINT fk_donation_admin FOREIGN KEY (approved_by_admin_id) REFERENCES administrators(admin_id) ON DELETE SET NULL
) ENGINE=InnoDB;

-- 7. BLOOD_REQUESTS Table (3NF)
CREATE TABLE blood_requests (
    request_id INT PRIMARY KEY AUTO_INCREMENT,
    patient_name VARCHAR(100) NOT NULL,
    blood_group_needed VARCHAR(5) NOT NULL,
    units_requested INT NOT NULL CHECK (units_requested > 0),
    hospital_id INT NOT NULL,
    contact_person VARCHAR(100) NOT NULL,
    contact_no VARCHAR(15) NOT NULL,
    request_date DATETIME DEFAULT CURRENT_TIMESTAMP,
    status ENUM('Pending', 'Approved', 'Rejected', 'Fulfilled') DEFAULT 'Pending',
    priority VARCHAR(20) DEFAULT 'Normal',
    admin_notes TEXT NULL,
    requested_by_user_id INT NULL,
    adjudicated_by_admin_id INT NULL,
    CONSTRAINT fk_req_blood_group FOREIGN KEY (blood_group_needed) REFERENCES blood_inventory(blood_group) ON UPDATE CASCADE,
    CONSTRAINT fk_req_hospital FOREIGN KEY (hospital_id) REFERENCES hospitals(hospital_id) ON UPDATE CASCADE,
    CONSTRAINT fk_req_user FOREIGN KEY (requested_by_user_id) REFERENCES users(user_id) ON DELETE SET NULL,
    CONSTRAINT fk_req_admin FOREIGN KEY (adjudicated_by_admin_id) REFERENCES administrators(admin_id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE VIEW v_blood_requests_3nf AS
SELECT
    r.request_id, r.patient_name, r.blood_group_needed, r.units_requested,
    h.hospital_id, h.hospital_name, r.contact_person, r.contact_no,
    r.request_date, r.status, r.priority, r.admin_notes
FROM blood_requests r
JOIN hospitals h ON r.hospital_id = h.hospital_id;

INSERT INTO administrators (username, password_hash) VALUES 
('admin', '$2b$10$wT8m9V4r2GqPqfO.u1i4yeYnCsmv4jP6XF4rA6CgE6.1w6K8fO8eG'),
('danish', '$2b$10$wT8m9V4r2GqPqfO.u1i4yeYnCsmv4jP6XF4rA6CgE6.1w6K8fO8eG');

INSERT INTO blood_inventory (blood_group, available_units) VALUES
('A+', 24), ('A-', 8), ('B+', 32), ('B-', 6), ('AB+', 14), ('AB-', 4), ('O+', 45), ('O-', 9);

INSERT INTO hospitals (hospital_name) VALUES
('AIIMS Bhopal'), ('Chirayu Medical College'), ('Bansal Hospital'), ('Hamidia Hospital');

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
SELECT donor_id, blood_group, 1, last_donation_date, 1 FROM donors WHERE last_donation_date IS NOT NULL;

INSERT INTO blood_requests (patient_name, blood_group_needed, units_requested, hospital_id, contact_person, contact_no, status, priority, request_date) VALUES
('Ramesh Chandra', 'O+', 2, (SELECT hospital_id FROM hospitals WHERE hospital_name = 'AIIMS Bhopal'), 'Dr. Alok Sen', '+91 9827011223', 'Pending', 'Emergency', '2026-11-21 10:15:00'),
('Kavita Joshi', 'B+', 3, (SELECT hospital_id FROM hospitals WHERE hospital_name = 'Chirayu Medical College'), 'Dr. Meena Nair', '+91 9893044556', 'Approved', 'High', '2026-11-20 16:40:00'),
('Sunil Yadav', 'AB-', 1, (SELECT hospital_id FROM hospitals WHERE hospital_name = 'Bansal Hospital'), 'Sister Neha', '+91 9425088990', 'Fulfilled', 'Normal', '2026-11-19 11:20:00'),
('Deepak Lodhi', 'O-', 2, (SELECT hospital_id FROM hospitals WHERE hospital_name = 'Hamidia Hospital'), 'Rajesh Lodhi', '+91 9752033445', 'Pending', 'Emergency', '2026-11-21 14:05:00');
