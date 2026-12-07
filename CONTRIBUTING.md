# Contributing

Bug reports, documentation improvements and pull requests are welcome. Describe
the expected and observed behavior, relevant app/OS versions, and reproduction
steps using a disposable test note. Do not attach private notes or credentials.
For vulnerabilities, follow [SECURITY.md](SECURITY.md).

Preserve existing note content and distinguish file receipt, insertion attempt,
editor return and actual visible insertion. Tests alone cannot prove the real
Samsung Notes integration works. See [PRD](docs/PRD.md) for the agreed behavior.

Before a PR, build and run the relevant checks:

```sh
bash scripts/build.sh
bash scripts/test.sh
```

Rust-only changes can also be checked on Linux with
`cargo test --locked --workspace`. Include the actual validation performed and
any device behavior that remains untested.
