# pfwd-registry

A small bash registry for local port forwards. Entries live in a JSON file and every change is checked for duplicate names and local ports.

## Usage

```sh
bin/pfwd add api 8080 127.0.0.1 3000
bin/pfwd list
bin/pfwd check
```

Run the test suite with `tests/run.sh`.
