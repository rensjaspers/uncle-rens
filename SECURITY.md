# Security

## Report a problem

Use a private [security advisory](https://github.com/rensjaspers/uncle-rens/security/advisories/new). Do not open a public issue for a vulnerability.

## Threat model

| Threat | Protection |
| --- | --- |
| A malicious or broken filter list | Lists are data, never code. Size limit, format checks, a check for sudden shrinkage, rules for whole top-level domains are refused, and a rollback |
| A list host is taken over | It can block too much or too little, but cannot redirect: only answers that lead nowhere are possible. "Previous versions" and your own rules undo it |
| Tampered downloads | HTTPS only, also after redirects. Lists have no signatures, so the host is trusted |
| Malformed DNS or IP packets | Bounds-checked parsing, limits on compression pointers, tests with random input |
| Forged DNS answers | Random query IDs and ports, and the question must match; only an error that is a bare header may leave it out. Plain DNS stays forgeable on the local network; use an encrypted resolver to prevent that |
| Oversized answers and floods | Limits on answer size, open TCP connections and download size |
| Damaged database | Checksum on open, then the previous generation |

The app installs no certificates and does not read HTTPS traffic. It uses no private Apple APIs.
