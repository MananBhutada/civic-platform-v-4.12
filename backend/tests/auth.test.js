jest.mock('../src/db', () => ({ query: jest.fn() }));
jest.mock('../src/services/emailService', () => ({ sendOTPEmail: jest.fn() }));

const db = require('../src/db');
const { logout } = require('../src/controllers/authController');

describe('authController.logout', () => {
  afterEach(() => jest.clearAllMocks());

  test('blacklists the authenticated request token using its expiry and user id', async () => {
    db.query.mockResolvedValueOnce({ rows: [], rowCount: 1 });
    const req = {
      token: 'signed.jwt.token',
      tokenExp: 1900000000,
      user: { id: 'citizen-uuid' },
    };
    const res = {
      payload: null,
      json(body) { this.payload = body; return this; },
    };

    await logout(req, res);

    expect(db.query).toHaveBeenCalledWith(
      expect.stringContaining('INSERT INTO token_blacklist'),
      ['signed.jwt.token', 'citizen-uuid', new Date(1900000000 * 1000)]
    );
    expect(res.payload).toEqual({ message: 'Logged out successfully' });
  });
});
