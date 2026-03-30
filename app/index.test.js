// What are these tests?
// Jest automatically runs these before every deployment.
// If any test fails → the CI/CD pipeline stops immediately.
// This prevents broken code from ever reaching production!

// We mock (fake) the database so tests don't need real PostgreSQL
jest.mock('./db', () => ({
  query: jest.fn(),
  pool:  { on: jest.fn() },
  runMigrations: jest.fn().mockResolvedValue(true)
}));

const request = require('supertest');
const { query } = require('./db');

// Reset mocks before each test
beforeEach(() => jest.clearAllMocks());

// Import app AFTER mocking
const { app } = require('./index');

describe('🏢 Employee Management System API', () => {

  // ── Health & Info ────────────────────────────────────────────
  test('GET / returns service info', async () => {
    const res = await request(app).get('/');
    expect(res.statusCode).toBe(200);
    expect(res.body.service).toBe('employee-management-system');
  });

  test('GET /health returns OK when DB connected', async () => {
    // Mock successful DB queries
    query.mockResolvedValueOnce({ rows: [{ '?column?': 1 }] });
    query.mockResolvedValueOnce({ rows: [{ count: '5' }] });

    const res = await request(app).get('/health');
    expect(res.statusCode).toBe(200);
    expect(res.body.status).toBe('OK');
    expect(res.body.database).toBe('connected');
    expect(res.body.employees).toBe(5);
  });

  test('GET /health returns DEGRADED when DB fails', async () => {
    query.mockRejectedValueOnce(new Error('DB connection failed'));
    const res = await request(app).get('/health');
    expect(res.statusCode).toBe(503);
    expect(res.body.status).toBe('DEGRADED');
  });

  test('GET /metrics returns Prometheus format', async () => {
    const res = await request(app).get('/metrics');
    expect(res.statusCode).toBe(200);
    expect(res.text).toContain('ems_http_requests_total');
  });

  // ── Employees CRUD ───────────────────────────────────────────
  test('GET /api/employees returns list', async () => {
    query.mockResolvedValueOnce({
      rows: [
        { id: 'uuid-1', first_name: 'Alice', last_name: 'Martin',
          email: 'alice@test.com', department: 'Engineering',
          position: 'Developer', salary: '85000', status: 'active' }
      ]
    });
    query.mockResolvedValueOnce({ rows: [{ count: '1' }] });

    const res = await request(app).get('/api/employees');
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.body.employees)).toBe(true);
    expect(res.body.count).toBe(1);
  });

  test('GET /api/employees/stats returns statistics', async () => {
    query.mockResolvedValueOnce({ rows: [{ count: '5' }] });
    query.mockResolvedValueOnce({ rows: [
      { department: 'Engineering', count: '2' }
    ]});
    query.mockResolvedValueOnce({ rows: [{ avg_salary: '85000.00' }] });
    query.mockResolvedValueOnce({ rows: [
      { status: 'active', count: '5' }
    ]});

    const res = await request(app).get('/api/employees/stats');
    expect(res.statusCode).toBe(200);
    expect(res.body.total_employees).toBe(5);
    expect(res.body.average_salary).toBeDefined();
  });

  test('GET /api/employees/:id returns employee', async () => {
    query.mockResolvedValueOnce({
      rows: [{ id: 'uuid-1', first_name: 'Alice',
               last_name: 'Martin', email: 'alice@test.com' }]
    });
    const res = await request(app).get('/api/employees/uuid-1');
    expect(res.statusCode).toBe(200);
    expect(res.body.first_name).toBe('Alice');
  });

  test('GET /api/employees/:id not found returns 404', async () => {
    query.mockResolvedValueOnce({ rows: [] });
    const res = await request(app).get('/api/employees/nonexistent');
    expect(res.statusCode).toBe(404);
  });

  test('POST /api/employees creates employee', async () => {
    const newEmployee = {
      id: 'new-uuid', first_name: 'John', last_name: 'Doe',
      email: 'john.doe@company.com', department: 'Engineering',
      position: 'Junior Developer', salary: 70000,
      status: 'active', created_at: new Date().toISOString()
    };
    query.mockResolvedValueOnce({ rows: [newEmployee] });

    const res = await request(app)
      .post('/api/employees')
      .send({
        first_name:  'John',
        last_name:   'Doe',
        email:       'john.doe@company.com',
        department:  'Engineering',
        position:    'Junior Developer',
        salary:      70000
      });
    expect(res.statusCode).toBe(201);
    expect(res.body.email).toBe('john.doe@company.com');
  });

  test('POST /api/employees validation error returns 400', async () => {
    const res = await request(app)
      .post('/api/employees')
      .send({ first_name: 'X' }); // missing required fields
    expect(res.statusCode).toBe(400);
    expect(res.body.details).toBeDefined();
    expect(res.body.details.length).toBeGreaterThan(0);
  });

  test('POST /api/employees duplicate email returns 409', async () => {
    const err = new Error('duplicate key'); err.code = '23505';
    query.mockRejectedValueOnce(err);

    const res = await request(app)
      .post('/api/employees')
      .send({
        first_name: 'Alice', last_name: 'Dup',
        email:      'alice.martin@company.com',
        department: 'Engineering', position: 'Dev', salary: 80000
      });
    expect(res.statusCode).toBe(409);
  });

  test('PATCH /api/employees/:id/status updates status', async () => {
    query.mockResolvedValueOnce({
      rows: [{ id: 'uuid-1', first_name: 'Alice',
               last_name: 'Martin', status: 'on_leave' }]
    });
    const res = await request(app)
      .patch('/api/employees/uuid-1/status')
      .send({ status: 'on_leave' });
    expect(res.statusCode).toBe(200);
    expect(res.body.status).toBe('on_leave');
  });

  test('DELETE /api/employees/:id removes employee', async () => {
    query.mockResolvedValueOnce({
      rows: [{ id: 'uuid-1',
               first_name: 'Alice', last_name: 'Martin' }]
    });
    const res = await request(app).delete('/api/employees/uuid-1');
    expect(res.statusCode).toBe(200);
    expect(res.body.message).toBe('Employee deleted');
  });
});
