# Account email validation and migration eligibility

## Design Rationale

### RATIONALE-001 · Keep profile editing independent of migration

Most customers edit profile contact details without taking part in account migration.

### RATIONALE-002 · Check account email before moving ownership

Migration requires a valid contact email so the destination team can notify the account owner.

## Structured Behavioral Pseudocode

```text
AccountProfile
  save_contact_email(email) -> Result
    BLOCK-001 | Validate ordinary profile email | Rationale RATIONALE-001
    Use Rails validates to reject a contact email with invalid format.
    Save the profile when the email format passes.
```

```text
AccountMigration
  check_eligibility(account) -> Result
    BLOCK-002 | Decide account migration eligibility | Rationale RATIONALE-002
    Use Rails validates to check the account email format before migration.
    Reject account migration when the account email is invalid.
    Allow an authorized support operator to request a manual exception.
    Send a notification when the request is resolved.

    BLOCK-003 | Validate the destination contact | Rationale —
    Use Rails validates to confirm the destination contact email.
```
