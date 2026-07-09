# DatumGuard-racket

This project is a Racket-based configuration framework scaffold that now includes a working multi-stage configuration pipeline.

## What is implemented

- CLI parsing for `--config`, `--debug`, `--dry-run`, `--mock`, `--validate`, `--help`, and `--config-help`
- Safe path resolution with basic root restriction
- Datum stream reader with size and depth guards
- Parser for simple datum forms
- Recursive expansion skeleton for `extends`, `include`, and `reference`
- Merge and override tracking for configuration layers
- Schema-based validation for common fields
- Warning analysis and execution planning
- Sample configuration, test cases, and example output

## How to run

Run the entry point with a sample configuration:

```bash
racket main.rkt --config examples/sample-config.rktd --validate --debug
```

## Tests

Run the test suite:

```bash
racket tests/config-test.rkt
```

## Example output

See [examples/sample-output.txt](examples/sample-output.txt) for a sample report.


## External usage

See [docs/USAGE.md](docs/USAGE.md) for CLI and library integration examples.
