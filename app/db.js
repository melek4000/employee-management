// What is this file?
// PostgreSQL is our database. This file creates a "pool" of
// connections. A pool = multiple open connections ready to use,
// so the app doesn't need to reconnect for every request.

const { Pool } = require('pg');

// Pool reads connection config from environment variables
// These are set by Kubernetes ConfigMap and Secret
const pool = new Pool({
  host:     process.env.DB_HOST     || 'localhost',
  port:     parseInt(process.env.DB_PORT || '5432'),
  database: process.env.DB_NAME     || 'ems_db',
  user:     process.env.DB_USER     || 'ems_user',
  password: process.env.DB_PASSWORD || 'password',
  max:      20,          // maximum 20 connections in pool
  idleTimeoutMillis:    30000,
  connectionTimeoutMillis: 2000,
});

// Test the connection when the app starts
pool.on('connect', () => {
  console.log('✅ Connected to PostgreSQL');
});

pool.on('error', (err) => {
  console.error('❌ PostgreSQL error:', err.message);
});

// Helper function: run a query safely
// Usage: await query('SELECT * FROM employees WHERE id=$1', [id])
const query = (text, params) => pool.query(text, params);

// Run the database migrations (create tables if they don't exist)
const runMigrations = async () => {
  const fs = require('fs');
  const path = require('path');
  try {
    const sql = fs.readFileSync(
      path.join(__dirname, 'migrations/init.sql'), 'utf8'
    );
    await pool.query(sql);
    console.log('✅ Database migrations completed');
  } catch (err) {
    console.error('❌ Migration error:', err.message);
    throw err;
  }
};

module.exports = { query, pool, runMigrations };
