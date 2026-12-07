# Security

NoteNaru is an experimental personal MVP. Its protocol and integration have not
received an independent security audit. Use a trusted local network and a test
note while evaluating it. The Android accessibility service is limited to the
documented Samsung Notes insertion path.

Connection codes expire and are consumed after successful pairing. The short
code is not the file encryption key. No cloud account or external relay is used.
Details and limitations are in [TRD](docs/TRD.md).

Report a suspected vulnerability through
[GitHub private vulnerability reporting](https://github.com/sumin220/NoteNaru/security/advisories/new).
Do not include pairing codes, internal keys, private notes, device serials or
unredacted logs in a public issue. Reproduce ordinary bugs with synthetic files.
