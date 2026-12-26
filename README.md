# iss-tracker-client-cli

Minimal headless client for [iss-tracker-server](https://github.com/buloz/iss-tracker-server).
It calls `GET /healthz` then `GET /api/iss/position`, decodes the protobuf
responses and exits with a non-zero code on failure. Its main purpose is to
act as a smoke test in pipelines, ahead of the real Flutter client.

Written in Dart to prepare the ground for the Flutter client (same SDK, same
`dart format` / `dart analyze` / `dart test` tooling).

## Usage

```bash
dart pub get
dart run bin/iss_client.dart                 # check: health then position
dart run bin/iss_client.dart health          # /healthz only
dart run bin/iss_client.dart position        # /api/iss/position only
dart run bin/iss_client.dart -u http://localhost:9090 --retries 10
```

Server URL: `--base-url`, else `$ISS_SERVER_URL`, else `http://localhost:8080`.
`--retries` / `--retry-delay-ms` retry `/healthz` while the server starts up.

Exit codes: `0` OK, `1` server unreachable or invalid response, `64` bad arguments.

## Protobuf contract

`proto/iss/v1/position.proto` is a **copy** of the server's file, which
remains the source of truth. The `proto-contract` CI job fails if the two
diverge. The generated Dart code is committed under `lib/src/gen/`.

Regenerate after changing the `.proto` (requires `protoc`):

```bash
dart pub global activate protoc_plugin
protoc -Iproto --dart_out=lib/src/gen proto/iss/v1/position.proto
```

## Tests

```bash
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart test
```

## End-to-end test (Docker)

Starts a wheretheiss.at stub, builds the server from GitHub (`main` branch,
or `SERVER_REF=<branch|tag>`) and runs the client against it:

```bash
docker compose -f compose.e2e.yaml up --build --abort-on-container-exit --exit-code-from client
docker compose -f compose.e2e.yaml down
```

## Docker

```bash
docker build -t iss-tracker-client-cli .
docker run --rm --network host iss-tracker-client-cli -u http://localhost:8080
```
