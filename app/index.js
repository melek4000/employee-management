// What is this file?
// This is the heart of our application.
// It starts the Express web server, connects to PostgreSQL,
// and exposes metrics that Prometheus will scrape every 15s.

require('dotenv').config();
const express     = require('express');
const cors        = require('cors');
const promClient  = require('prom-client');
const os          = require('os');
const { runMigrations } = require('./db');
const employeesRouter   = require('./routes/employees');

const app  = express();
const PORT = process.env.PORT || 3000;

// Allow requests from any origin (needed for frontend apps)
app.use(cors());
// Parse JSON request bodies
app.use(express.json());

// ── Prometheus Metrics Setup ─────────────────────────────────
// Prometheus is a monitoring tool. It "scrapes" (reads) our
// /metrics endpoint every 15 seconds and stores the data.
// Grafana then reads from Prometheus to draw charts.

const register = new promClient.Registry();
// Collect default Node.js metrics (memory, CPU, etc.)
promClient.collectDefaultMetrics({ register });

// Count every HTTP request
const httpRequests = new promClient.Counter({
  name:       'ems_http_requests_total',
  help:       'Total HTTP requests to EMS API',
  labelNames: ['method', 'route', 'status'],
  registers:  [register]
});

// Measure how long requests take
const httpDuration = new promClient.Histogram({
  name:       'ems_http_duration_seconds',
  help:       'HTTP request duration in seconds',
  labelNames: ['method', 'route'],
  buckets:    [0.05, 0.1, 0.3, 0.5, 1, 2, 5],
  registers:  [register]
});

// Track total employee count
const employeeGauge = new promClient.Gauge({
  name:      'ems_employees_total',
  help:      'Total number of employees in the system',
  registers: [register]
});

// Middleware: measure every request automatically
app.use((req, res, next) => {
  const end = httpDuration.startTimer({
    method: req.method, route: req.path
  });
  res.on('finish', () => {
    httpRequests.inc({
      method: req.method,
      route:  req.path,
      status: res.statusCode
    });
    end();
  });
  next();
});

// ── Routes ───────────────────────────────────────────────────
app.use('/api/employees', employeesRouter);

// Root — API information
app.get('/', (req, res) => {
  res.json({
    service:     'employee-management-system',
    version:     process.env.APP_VERSION || '1.0.0',
    hostname:    os.hostname(),  // shows which K8s pod replied
    environment: process.env.NODE_ENV || 'development',
    endpoints: {
      employees: 'GET/POST/PUT/DELETE /api/employees',
      stats:     'GET /api/employees/stats',
      health:    'GET /health',
      metrics:   'GET /metrics'
    }
  });
});

// Health check — Kubernetes calls this to know if pod is alive
// If it returns 200 → pod is healthy
// If it fails 3 times → Kubernetes restarts the pod!
app.get('/health', async (req, res) => {
  try {
    const { query } = require('./db');
    await query('SELECT 1');  // test DB connection
    const result = await query('SELECT COUNT(*) FROM employees');
    const count  = parseInt(result.rows[0].count);
    employeeGauge.set(count);  // update Prometheus gauge

    res.status(200).json({
      status:    'OK',
      database:  'connected',
      employees: count,
      uptime:    `${Math.floor(process.uptime())}s`,
      hostname:  os.hostname(),
      version:   process.env.APP_VERSION || '1.0.0'
    });
  } catch (err) {
    res.status(503).json({
      status:   'DEGRADED',
      database: 'disconnected',
      error:    err.message
    });
  }
});

// Metrics endpoint — Prometheus scrapes this every 15 seconds
app.get('/metrics', async (req, res) => {
  res.set('Content-Type', register.contentType);
  res.end(await register.metrics());
});

// ── Start Server ─────────────────────────────────────────────
const startServer = async () => {
  try {
    await runMigrations();   // create tables if they don't exist
    const server = app.listen(PORT, () =>
      console.log(`🏢 EMS API running on port ${PORT}`)
    );
    module.exports = { app, server };
  } catch (err) {
    console.error('Failed to start:', err.message);
    process.exit(1);
  }
};

startServer();

// Export for tests (Jest needs this)
module.exports = { app };
