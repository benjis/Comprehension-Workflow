# Ruby preferences

- Prefer a readable `if` or `case` for business paths that update different state. Use compact guards for simple preconditions when the reason for exiting is obvious.
- When the approved interface leaves the representation open, give distinct names to business outcomes that would otherwise share a `nil` return. Keep `nil` where it clearly represents an absent value.
