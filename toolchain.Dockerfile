# The CMake / protoc / pkg-config toolchain `make build`, `make test` and `make release` run the
# library build, the test suite and the packaging dry-run in (USE_DOCKER_TOOLCHAIN in the Makefile),
# so the archive a release attaches to its GitHub release is always built here. Same base and the
# same packages as .github/workflows/ci.yml installs on its ubuntu-24.04 runner, so the release
# build matches CI: ubuntu-24.04 ships protobuf 3.21.12, the runtime the committed gencode in api/
# requires. Pinned by digest so the toolchain cannot move under a release. openssl is the one
# addition: the TLS tests mint their PKI with it, and the GitHub runner image ships it preinstalled.
# libcurl4-openssl-dev is the HTTP client of the optional Keycloak token transport
# (client/ondewo/client/keycloak_curl.h) the tests compile.
FROM ubuntu:24.04@sha256:224a1869083a311ef3f13648a154ba79832fbef6364d31493642ca03082da254
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential cmake pkg-config \
        protobuf-compiler libprotobuf-dev \
        protobuf-compiler-grpc libgrpc++-dev libgrpc-dev libabsl-dev \
        libgtest-dev gcovr openssl libcurl4-openssl-dev \
    && rm -rf /var/lib/apt/lists/*
