# Implementation preferences

- Choose names that state the role of a value. For example, `remaining_capacity` tells me why the count matters.
- Use distinct result meanings for outcomes that the caller handles differently. Reuse a type already established by the design when it communicates those outcomes clearly.
- For a simple formatter, prefer a direct return value and a descriptive function name.
