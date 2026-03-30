-- What is this file?
-- SQL (Structured Query Language) creates tables in PostgreSQL.
-- This runs once when the database starts to create our structure.

-- Create departments table first (employees belong to departments)
CREATE TABLE IF NOT EXISTS departments (
  id          SERIAL PRIMARY KEY,        -- auto-incremented ID
  name        VARCHAR(100) NOT NULL UNIQUE,
  description TEXT,
  created_at  TIMESTAMP DEFAULT NOW()
);

-- Create employees table
CREATE TABLE IF NOT EXISTS employees (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  first_name  VARCHAR(100) NOT NULL,
  last_name   VARCHAR(100) NOT NULL,
  email       VARCHAR(200) NOT NULL UNIQUE,
  phone       VARCHAR(20),
  department  VARCHAR(100) NOT NULL,
  position    VARCHAR(100) NOT NULL,
  salary      DECIMAL(10,2) NOT NULL CHECK (salary > 0),
  hire_date   DATE NOT NULL DEFAULT CURRENT_DATE,
  status      VARCHAR(20) DEFAULT 'active'
               CHECK (status IN ('active','inactive','on_leave')),
  created_at  TIMESTAMP DEFAULT NOW(),
  updated_at  TIMESTAMP DEFAULT NOW()
);

-- Create index for faster searches by department
CREATE INDEX IF NOT EXISTS idx_employees_department
  ON employees(department);

-- Create index for faster searches by status
CREATE INDEX IF NOT EXISTS idx_employees_status
  ON employees(status);

-- Seed departments with sample data
INSERT INTO departments (name, description) VALUES
  ('Engineering',  'Software development and infrastructure'),
  ('HR',           'Human resources and recruitment'),
  ('Finance',      'Accounting and financial planning'),
  ('Marketing',    'Brand, campaigns and communications'),
  ('Operations',   'Day-to-day business operations')
ON CONFLICT (name) DO NOTHING;

-- Seed employees with sample data
INSERT INTO employees
  (first_name, last_name, email, phone,
   department, position, salary, hire_date) VALUES
  ('Alice',   'Martin',   'alice.martin@company.com',
   '+1-555-0101', 'Engineering',
   'Senior Developer', 95000, '2022-03-15'),
  ('Bob',     'Johnson',  'bob.johnson@company.com',
   '+1-555-0102', 'Engineering',
   'DevOps Engineer', 88000, '2021-06-01'),
  ('Carol',   'Williams', 'carol.williams@company.com',
   '+1-555-0103', 'HR',
   'HR Manager', 72000, '2020-09-10'),
  ('David',   'Brown',    'david.brown@company.com',
   '+1-555-0104', 'Finance',
   'Financial Analyst', 78000, '2023-01-20'),
  ('Emma',    'Davis',    'emma.davis@company.com',
   '+1-555-0105', 'Marketing',
   'Marketing Lead', 82000, '2022-07-05')
ON CONFLICT (email) DO NOTHING;
