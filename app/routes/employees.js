// What is this file?
// These are our API routes. Each route handles a different
// HTTP request from the frontend or other services.
// CRUD = Create, Read, Update, Delete

const express = require('express');
const { query } = require('../db');
const router  = express.Router();

// ── Validation helper ────────────────────────────────────────
const validateEmployee = (body) => {
  const errors = [];
  const { first_name, last_name, email,
          department, position, salary } = body;

  if (!first_name || first_name.trim().length < 2)
    errors.push('first_name must be at least 2 characters');
  if (!last_name || last_name.trim().length < 2)
    errors.push('last_name must be at least 2 characters');
  if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email))
    errors.push('valid email is required');
  if (!department || department.trim().length < 2)
    errors.push('department is required');
  if (!position || position.trim().length < 2)
    errors.push('position is required');
  if (!salary || isNaN(salary) || Number(salary) <= 0)
    errors.push('salary must be a positive number');

  return errors;
};

// ── GET /employees ── List all with filters ───────────────────
// Supports: ?department=Engineering  ?status=active  ?search=Alice
router.get('/', async (req, res) => {
  try {
    const { department, status, search, limit = 50, offset = 0 } = req.query;
    let sql    = 'SELECT * FROM employees WHERE 1=1';
    const params = [];
    let   i      = 1;

    if (department) { sql += ` AND department=$${i++}`; params.push(department); }
    if (status)     { sql += ` AND status=$${i++}`;     params.push(status); }
    if (search)     {
      sql += ` AND (first_name ILIKE $${i} OR last_name ILIKE $${i} OR email ILIKE $${i})`;
      params.push(`%${search}%`); i++;
    }

    sql += ` ORDER BY created_at DESC LIMIT $${i++} OFFSET $${i++}`;
    params.push(Number(limit), Number(offset));

    const result = await query(sql, params);

    // Get total count for pagination
    let countSql = 'SELECT COUNT(*) FROM employees WHERE 1=1';
    const countParams = params.slice(0, params.length - 2);
    if (department) countSql += ` AND department=$1`;
    if (status)     countSql += ` AND status=$${department ? 2 : 1}`;

    const countResult = await query(countSql, countParams);

    res.json({
      total:     parseInt(countResult.rows[0].count),
      count:     result.rows.length,
      limit:     Number(limit),
      offset:    Number(offset),
      employees: result.rows
    });
  } catch (err) {
    console.error('GET /employees error:', err);
    res.status(500).json({ error: 'Database error', message: err.message });
  }
});

// ── GET /employees/stats ── Dashboard statistics ──────────────
router.get('/stats', async (req, res) => {
  try {
    const [total, byDept, avgSalary, byStatus] = await Promise.all([
      query('SELECT COUNT(*) FROM employees'),
      query(`SELECT department, COUNT(*) as count
             FROM employees GROUP BY department ORDER BY count DESC`),
      query('SELECT AVG(salary)::numeric(10,2) as avg_salary FROM employees'),
      query(`SELECT status, COUNT(*) as count
             FROM employees GROUP BY status`)
    ]);

    res.json({
      total_employees: parseInt(total.rows[0].count),
      by_department:   byDept.rows,
      average_salary:  parseFloat(avgSalary.rows[0].avg_salary),
      by_status:       byStatus.rows
    });
  } catch (err) {
    res.status(500).json({ error: 'Stats error', message: err.message });
  }
});

// ── GET /employees/:id ── Get single employee ─────────────────
router.get('/:id', async (req, res) => {
  try {
    const result = await query(
      'SELECT * FROM employees WHERE id=$1', [req.params.id]
    );
    if (result.rows.length === 0)
      return res.status(404).json({ error: 'Employee not found' });
    res.json(result.rows[0]);
  } catch (err) {
    res.status(500).json({ error: 'Database error', message: err.message });
  }
});

// ── POST /employees ── Create new employee ────────────────────
router.post('/', async (req, res) => {
  const errors = validateEmployee(req.body);
  if (errors.length > 0)
    return res.status(400).json({ error: 'Validation failed', details: errors });

  const { first_name, last_name, email, phone,
          department, position, salary, hire_date } = req.body;
  try {
    const result = await query(`
      INSERT INTO employees
        (first_name, last_name, email, phone,
         department, position, salary, hire_date)
      VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
      RETURNING *`,
      [first_name.trim(), last_name.trim(), email.trim(),
       phone || null, department.trim(), position.trim(),
       parseFloat(salary), hire_date || new Date().toISOString().split('T')[0]]
    );
    res.status(201).json(result.rows[0]);
  } catch (err) {
    if (err.code === '23505')  // unique_violation
      return res.status(409).json({ error: 'Email already exists' });
    res.status(500).json({ error: 'Database error', message: err.message });
  }
});

// ── PUT /employees/:id ── Full update ─────────────────────────
router.put('/:id', async (req, res) => {
  const errors = validateEmployee(req.body);
  if (errors.length > 0)
    return res.status(400).json({ error: 'Validation failed', details: errors });

  const { first_name, last_name, email, phone,
          department, position, salary, status } = req.body;
  try {
    const result = await query(`
      UPDATE employees SET
        first_name=$1, last_name=$2, email=$3, phone=$4,
        department=$5, position=$6, salary=$7, status=$8,
        updated_at=NOW()
      WHERE id=$9 RETURNING *`,
      [first_name.trim(), last_name.trim(), email.trim(),
       phone || null, department.trim(), position.trim(),
       parseFloat(salary), status || 'active', req.params.id]
    );
    if (result.rows.length === 0)
      return res.status(404).json({ error: 'Employee not found' });
    res.json(result.rows[0]);
  } catch (err) {
    if (err.code === '23505')
      return res.status(409).json({ error: 'Email already exists' });
    res.status(500).json({ error: 'Database error', message: err.message });
  }
});

// ── PATCH /employees/:id/status ── Change status only ─────────
router.patch('/:id/status', async (req, res) => {
  const { status } = req.body;
  const allowed = ['active', 'inactive', 'on_leave'];
  if (!status || !allowed.includes(status))
    return res.status(400).json({
      error: `status must be one of: ${allowed.join(', ')}`
    });
  try {
    const result = await query(
      `UPDATE employees SET status=$1, updated_at=NOW()
       WHERE id=$2 RETURNING id, first_name, last_name, status`,
      [status, req.params.id]
    );
    if (result.rows.length === 0)
      return res.status(404).json({ error: 'Employee not found' });
    res.json(result.rows[0]);
  } catch (err) {
    res.status(500).json({ error: 'Database error', message: err.message });
  }
});

// ── DELETE /employees/:id ── Remove employee ──────────────────
router.delete('/:id', async (req, res) => {
  try {
    const result = await query(
      'DELETE FROM employees WHERE id=$1 RETURNING id, first_name, last_name',
      [req.params.id]
    );
    if (result.rows.length === 0)
      return res.status(404).json({ error: 'Employee not found' });
    res.json({
      message:  'Employee deleted',
      employee: result.rows[0]
    });
  } catch (err) {
    res.status(500).json({ error: 'Database error', message: err.message });
  }
});

module.exports = router;
