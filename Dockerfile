# syntax=docker/dockerfile:1
FROM dart:3.14 AS build
WORKDIR /app
# Dependencies first, to benefit from Docker layer caching.
COPY pubspec.yaml pubspec.lock ./
RUN dart pub get
COPY . .
RUN mkdir -p /out && dart pub get --offline && dart compile exe bin/iss_client.dart -o /out/iss_client

# /runtime holds the bare minimum (libc, certificates) for an AOT executable.
FROM scratch
COPY --from=build /runtime/ /
COPY --from=build /out/iss_client /iss_client
ENTRYPOINT ["/iss_client"]
CMD ["check"]
