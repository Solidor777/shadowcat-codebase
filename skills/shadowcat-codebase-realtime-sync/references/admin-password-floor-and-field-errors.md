# Admin password floor and field-named errors

Read before touching `http::routes::validate_password_policy`, `AppError::UnprocessableField`, `auth::setup` or the first-run Setup form.

- `validate_password_policy(password, admin)` is the ONE password rule: 12 (`MIN_ADMIN_PASSWORD_LEN`) when `admin`, else 8 (`MIN_PASSWORD_LEN`), plus the `MAX_PASSWORD_BYTES` ceiling. Every password-setting path passes whether the account is, or is being made, an admin: `create_user` (the requested role), `reset_user_password` (the target's STORED role, never the caller's; `NotFound` first), `change_own_password` (the caller's role) and `auth::setup::create_admin`. A new password-setting path must call it with the right `admin`. No route promotes an existing user to admin today; one added later needs the check.
- The server measures `password.len()` (UTF-8 bytes); the Setup form and `ChangePasswordForm` count `.length` (UTF-16 units). They agree for ASCII only. `Setup.svelte`'s `MIN_ADMIN_PASSWORD_LENGTH` restates the server constant; change both together.
- A failure is `AppError::UnprocessableField { field, message }`: HTTP 422 whose body carries `field` (`"username"`, `"password"`) so a form puts the message under the right input. `validate_username` uses the same variant.
- A config-file admin under 12 characters is a startup failure, not a skipped seed: `bootstrap_admin` maps a `password` field error to "the configured admin <message>" and returns it from startup, as it does for a bad configured username. E2E and seed fixtures therefore use admin passwords of 12 or more characters.
