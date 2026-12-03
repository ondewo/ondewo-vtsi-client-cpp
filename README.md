<div align="center">
  <table>
    <tr>
      <td>
        <a href="https://ondewo.com/">
            <img width="400px" src="https://raw.githubusercontent.com/ondewo/ondewo-logos/master/ondewo_we_automate_your_phone_calls.png"/>
        </a>
      </td>
    </tr>
    <tr>
       <td align="center">
          <a href="https://www.linkedin.com/company/ondewo"><img width="40px" src="https://cdn-icons-png.flaticon.com/512/3536/3536505.png"></a>
          <a href="https://www.facebook.com/ondewo"><img width="40px" src="https://cdn-icons-png.flaticon.com/512/733/733547.png"></a>
          <a href="https://twitter.com/ondewo"><img width="40px" src="https://cdn-icons-png.flaticon.com/512/733/733579.png"></a>
          <a href="https://www.instagram.com/ondewo.ai/"><img width="40px" src="https://cdn-icons-png.flaticon.com/512/174/174855.png"></a>
       </td>
    </tr>
  </table>
  <h1 align="center">
    ONDEWO VTSI Client C++
  </h1>
</div>

## Overview

`ondewo-vtsi-client-cpp` is the C++ gRPC client library for the
[ONDEWO VTSI API](https://github.com/ondewo/ondewo-vtsi-api) - ONDEWO's Virtual Telephony Server Interface service. It is a
compiled version of that API, generated with the
[ONDEWO PROTO COMPILER](https://github.com/ondewo/ondewo-proto-compiler). The API
[documentation](https://ondewo.github.io) describes every service and message in detail.

ONDEWO APIs use [Protocol Buffers](https://github.com/google/protobuf) version 3 (proto3) as their Interface
Definition Language (IDL) to define the API interface and the structure of the payload messages. The same
interface definition is used for the gRPC versions of the API in all languages.

Apart from the header-only channel helper in `client/`, everything this repository ships is generated:

| Path                            | What it is                                                               |
| ------------------------------- | ------------------------------------------------------------------------ |
| `api/`                          | the generated stubs - `*.pb.h` / `*.pb.cc` and `*.grpc.pb.h` / `*.grpc.pb.cc` |
| `public-api.h`                  | umbrella header that `#include`s every generated header                  |
| `CMakeLists.txt`                | builds the stubs into a static library and installs a CMake package      |
| `ondewo-client-config.cmake.in` | template for the installed `<library>-config.cmake`                      |
| `ondewo-vtsi-api/`                   | submodule - the `.proto` source of truth                                 |
| `ondewo-proto-compiler/`        | submodule - the code generator, pinned to a release tag                  |
| `client/ondewo/client/channel.h` | **hand-written** - TLS / mutual-TLS channel factory, see [below](#tls-mutual-tls-and-certificates) |

The generated sources are committed deliberately: C++ has no package registry, so a git tag is this client's
distribution channel and a plain `git clone` has to yield a buildable CMake project.

## Requirements

To **consume** the library:

- CMake >= 3.22 and a C++17 compiler
- `libprotobuf-dev` and `libgrpc++-dev` (plus `libgrpc-dev`, which ships `gRPCConfig.cmake`)

protobuf C++ gives
[no cross-version guarantee](https://protobuf.dev/support/cross-version-runtime-guarantee/) between generated
code and runtime - they must match **exactly**. The stubs in `api/` are generated against the protobuf and gRPC
versions pinned by `ondewo-proto-compiler/cpp/Dockerfile` (`ARG PROTOBUF_VERSION` / `ARG GRPC_VERSION`), which
are the versions Debian stable and Ubuntu 24.04 ship. If your distribution ships a different protobuf, the
committed stubs do not compile against it, and `make build` does not change that: it always regenerates them with
the compiler image's pinned `protoc` and compiles them in the `toolchain.Dockerfile` image (Ubuntu 24.04) against
the same pinned versions.

To **regenerate, build, test or release** the client from this repository you need only `make`, `git`, Docker
and `perl`: code generation runs in the `ondewo-cpp-proto-compiler` image, CMake, protobuf/gRPC and GoogleTest
come from the `toolchain.Dockerfile` image and `gh` from the `gh.Dockerfile` image, each run as your user.

## Setup

### Install the published release archive

C++ has no package registry, so every [GitHub release](https://github.com/ondewo/ondewo-vtsi-client-cpp/releases)
carries the built package as an asset: `ondewo_vtsi_client-<version>-<platform>.tar.gz`, plus a
`.sha256` next to it. The archive is the CMake install tree - the static library, the public headers and the
package-config files - so consuming it is one `find_package`, with no compiler run and no Docker.

```shell
version=9.0.0
platform=linux-x86_64     ## uname -s | tr A-Z a-z, then uname -m
archive=ondewo_vtsi_client-${version}-${platform}.tar.gz

gh release download "${version}" --repo ondewo/ondewo-vtsi-client-cpp --pattern "${archive}*"
sha256sum -c "${archive}.sha256"          ## macOS: shasum -a 256 -c
tar -xzf "${archive}" -C /opt             ## anywhere - the package is relocatable
```

Then point CMake at the extracted directory and consume it exactly as you would a system-installed package:

```cmake
find_package(ondewo_vtsi_client CONFIG REQUIRED)
target_link_libraries(my_app PRIVATE ondewo::ondewo_vtsi_client)
```

```shell
cmake -S . -B build -DCMAKE_PREFIX_PATH=/opt/ondewo_vtsi_client-${version}-${platform}
```

`#include "public-api.h"` then reaches the whole API surface; the exported target carries the include
directory and re-finds `Protobuf` and `gRPC` on your machine.

Two things the archive does **not** do, both by construction:

- It is a **binary** artifact for one platform, and protobuf gives
  [no cross-version guarantee](https://protobuf.dev/support/cross-version-runtime-guarantee/) between generated
  code and runtime. `PACKAGE-INFO.txt` inside the archive records the platform, the `protoc`, the
  `libprotobuf`/`libgrpc++` and the compiler it was built with - if your protobuf differs, build from source
  with one of the two options below instead.
- It is not registered with vcpkg, Conan or any other package manager, and there is nothing to `install` from a
  registry. The release asset and the git tag are the whole distribution story.

### Build from source

Using CMake `FetchContent` - no Docker, no install step:

```cmake
include(FetchContent)
# The library, target and package name. Set it BEFORE MakeAvailable: the built-in default is the
# generic `ondewo_grpc_client`, which collides if you pull in more than one ONDEWO C++ client.
set(ONDEWO_LIBRARY_NAME ondewo_vtsi_client CACHE STRING "" FORCE)
FetchContent_Declare(
  ondewo_vtsi_client
  GIT_REPOSITORY https://github.com/ondewo/ondewo-vtsi-client-cpp.git
  GIT_TAG        9.0.0)
FetchContent_MakeAvailable(ondewo_vtsi_client)

# Note the UNqualified target name: the `ondewo::` namespace is created by the install/export step
# below, so it does not exist when the project is pulled in with add_subdirectory/FetchContent.
target_link_libraries(my_app PRIVATE ondewo_vtsi_client)
```

`FetchContent_MakeAvailable` runs `add_subdirectory`, so this client's `install()` rules become part of your
project's install as well. Pass `EXCLUDE_FROM_ALL` to `FetchContent_Declare` (CMake >= 3.28) if that is not
what you want.

Using a system-wide install:

```shell
git clone https://github.com/ondewo/ondewo-vtsi-client-cpp.git
cd ondewo-vtsi-client-cpp
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release \
  -DONDEWO_LIBRARY_NAME=ondewo_vtsi_client \
  -DCMAKE_INSTALL_PREFIX=/usr/local
cmake --build build --parallel
sudo cmake --install build
```

Then, in the consuming project:

```cmake
find_package(ondewo_vtsi_client CONFIG REQUIRED)
target_link_libraries(my_app PRIVATE ondewo::ondewo_vtsi_client)
```

### Develop on this repository

Setting up a development checkout of this repository itself:

```shell
git clone https://github.com/ondewo/ondewo-vtsi-client-cpp.git   ## Clone repository
cd ondewo-vtsi-client-cpp                                        ## Change into repo directory
make setup_developer_environment_locally              ## Submodules + pre-commit hooks
make build                                            ## Regenerate the stubs and build the library
make test                                             ## Verify the result
```

## Usage

Every message and service stub is reachable through the umbrella header. Include it, or include the single
generated header you need (`api/ondewo/vtsi/<file>.grpc.pb.h`) to keep compile times down.

Requests are authenticated with a bearer token passed as gRPC call metadata. The key is the lowercase
`authorization` - gRPC rejects metadata keys containing uppercase characters. The example below sets a token you
obtained yourself; to have the SDK log in to Keycloak, keep the token fresh and attach it to every call, see
[Keycloak authentication](#keycloak-authentication).

```cpp
#include <cstdlib>
#include <memory>
#include <string>

#include <grpcpp/grpcpp.h>

#include "public-api.h"

int main() {
  // Use grpc::InsecureChannelCredentials() only against a local, unencrypted deployment.
  auto channel = grpc::CreateChannel("vtsi.ondewo.com:443", grpc::SslCredentials({}));

  // Replace Services/Request/Response with the service you need - see the API documentation.
  auto stub = ondewo::vtsi::Services::NewStub(channel);

  grpc::ClientContext context;
  context.AddMetadata("authorization", "Bearer " + std::string(getenv("ONDEWO_TOKEN")));

  ondewo::vtsi::Request request;
  ondewo::vtsi::Response response;

  const grpc::Status status = stub->SomeRpc(&context, request, &response);
  if (!status.ok()) {
    return 1;
  }
  return 0;
}
```

To open the channel with TLS or mutual TLS from PEM content, use `<ondewo/client/channel.h>` - see
[TLS, mutual TLS and certificates](#tls-mutual-tls-and-certificates).

## TLS, mutual TLS and certificates

gRPC encrypts with **TLS**. "SSL" in names such as `grpc::SslCredentials` or `SetSslTargetNameOverride` is legacy
naming; no SSL protocol version is ever negotiated.

The hand-written, header-only helper `<ondewo/client/channel.h>` (source under `client/`, installed next to
the generated headers and linked through the same `ondewo::ondewo_vtsi_client` target) builds the channel from a
`ondewo::client::ClientConfig`. It behaves exactly like the other ONDEWO SDKs (reference:
[ondewo-client-utils-python](https://github.com/ondewo/ondewo-client-utils-python)):

| Mode                               | `use_secure_channel` | Config fields                                                          |
|------------------------------------|----------------------|------------------------------------------------------------------------|
| Plaintext (not for production)     | `false`              | none                                                                   |
| TLS, platform trust store          | `true` (default)     | none (`grpc_cert` empty)                                               |
| TLS, custom CA                     | `true`               | `grpc_cert` = PEM of the CA that signed the server certificate         |
| Mutual TLS                         | `true`               | `grpc_cert` (or empty for the trust store) plus `grpc_client_cert` and `grpc_client_key` |

Rules the code enforces:

- The three PEM fields hold **PEM content**, **not file paths**. Read the files yourself (see below).
- `grpc_client_cert` and `grpc_client_key` go together. Setting only one makes `ValidateConfig` /
  `CreateChannelCredentials` / `CreateChannel` return `INVALID_ARGUMENT` **before gRPC is called**: grpc-core does
  not report half an identity, it can `abort()` the whole process. Both empty means server-authenticated TLS.
- `use_secure_channel = false` with a client certificate returns `INVALID_ARGUMENT` instead of silently dropping
  the identity. A plaintext channel otherwise works, and writes a warning naming `host:port` to `std::clog`
  (redirect `std::clog` to route it into your logging).
- Errors are returned as `grpc::Status`, never thrown, so the header works with `-fno-exceptions`. No error message
  renders a PEM, a key or the config; they name the field and `host:port`.
- `ClientConfig::ToString()` / `operator<<` print the certificates as their size only and a non-empty
  `grpc_client_key` as `***REDACTED***` (an empty one stays empty).
- A bare IPv6 literal host is bracketed (`::1` connects to `[::1]:50051`); a bracketed host or one with a scheme
  (`ipv6:[::1]`, `dns:///...`, `unix:/...`) is used as it is.
- The server certificate is verified against `grpc_cert` (or the trust store), and the host you connect to must
  match one of the certificate's subject alternative names (SAN). When you connect by IP and the certificate has no
  IP SAN, set `args.SetSslTargetNameOverride("<name in the SAN>")` on the channel arguments.

```cpp
#include <fstream>
#include <iostream>
#include <iterator>
#include <memory>
#include <string>

#include <ondewo/client/channel.h>

#include "public-api.h"

std::string ReadFile(const std::string& path) {
  std::ifstream in(path, std::ios::binary);
  return std::string(std::istreambuf_iterator<char>(in), std::istreambuf_iterator<char>());
}

int main() {
  ondewo::client::ClientConfig config;
  config.host = "10.0.0.5";
  config.port = "50051";
  config.grpc_cert = ReadFile("certs/ca.pem");
  config.grpc_client_cert = ReadFile("certs/client.pem");  // leave both out for server-authenticated TLS
  config.grpc_client_key = ReadFile("certs/client.key");

  grpc::ChannelArguments args = ondewo::client::DefaultChannelArguments();
  args.SetSslTargetNameOverride("vtsi.example.internal");  // only when connecting by IP

  std::shared_ptr<grpc::Channel> channel;
  const grpc::Status status = ondewo::client::CreateChannel(config, args, &channel);
  if (!status.ok()) {
    std::cerr << status.error_message() << '\n';  // never contains a PEM or the key
    return 1;
  }
  // One channel serves every stub of the server: one connection, one TLS handshake.
  auto stub = ondewo::vtsi::Calls::NewStub(channel);
  return 0;
}
```

`CreateChannel(config, &channel)` uses `DefaultChannelArguments()` unchanged. Those are the channel options of the
other ONDEWO SDKs: maximum message size 2^31-1 both ways, `keepalive_time_ms=30000`, `keepalive_timeout_ms=20000`,
`keepalive_permit_without_calls=0`, `http2.max_pings_without_data=2`, `http2.ping_timeout_ms=20000` and
`max_reconnect_backoff_ms=5000`. Gaps: gRPC 1.51 (the version the stubs are pinned to) does not know
`grpc.http2.ping_timeout_ms` and ignores it - it waits `keepalive_timeout_ms` for a ping reply instead, which is the
same 20 s; and the per-method retry policy of the Python SDKs (retry idempotent methods only) is not applied, so only
gRPC's transparent retries are active. Add a `grpc.service_config` to the arguments if you need retries.

### A test PKI with openssl

A CA, a server certificate with SANs, and a client certificate with the `clientAuth` extended key usage. For tests
only: the keys are unencrypted. `tests/test_tls.cc` generates the same PKI at test time.

```bash
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 365 \
  -subj "/CN=Test CA" -keyout ca.key -out ca.pem

printf 'subjectAltName=DNS:localhost,IP:127.0.0.1,IP:::1\nextendedKeyUsage=serverAuth\n' > server.ext
openssl req -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes \
  -subj "/CN=localhost" -keyout server.key -out server.csr
openssl x509 -req -in server.csr -CA ca.pem -CAkey ca.key -CAcreateserial -days 365 \
  -extfile server.ext -out server.pem

printf 'extendedKeyUsage=clientAuth\n' > client.ext
openssl req -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes \
  -subj "/CN=my-client" -keyout client.key -out client.csr
openssl x509 -req -in client.csr -CA ca.pem -CAkey ca.key -CAcreateserial -days 365 \
  -extfile client.ext -out client.pem

chmod 600 *.key
openssl verify -CAfile ca.pem server.pem client.pem
```

The client then uses `ca.pem` / `client.pem` / `client.key`; a server that requires client certificates uses
`server.pem` / `server.key` and trusts `ca.pem` for its clients.

### TLS security notes

- `ClientConfig` holds the private key in memory as plain text. Load it from a file with mode `0600` or from a
  secret store at startup; never commit it and never hard-code it.
- `ToString()` redacts the key, but any serialization of the config you write yourself (JSON, a settings file)
  carries it in clear text unless you leave it out: treat such a file as a secret.
- Do not log the raw fields; log `config` (its `operator<<`) or `config.HostAndPort()`.

### TLS troubleshooting

A failed handshake comes back as status `UNAVAILABLE` on the first RPC; the cause is in `status.error_message()` and
in the gRPC log (`GRPC_VERBOSITY=debug GRPC_TRACE=tsi` for more):

- **`Ssl handshake failed: SSL_ERROR_SSL: ... certificate verify failed`**: `grpc_cert` is not the CA that issued the server certificate, or the server does not send its intermediate
  certificates. With an empty `grpc_cert` the server's CA is not in the platform trust store.
- **`Peer name <host> is not in peer certificate`** (newer gRPC: `Hostname Verification Check failed`): the host
  you connect to is not in the server certificate's SAN. Connect by a name in the SAN, add the SAN, or set
  `SetSslTargetNameOverride`.
- **`Socket closed`** (or another `UNAVAILABLE`) against a server that requires client certificates: no client
  certificate was presented, or one the server's CA did not issue. The server log names the reason (e.g.
  `peer did not return a certificate` / `certificate verify failed`). Set `grpc_client_cert` / `grpc_client_key`.
- **`empty address list`** with `Could not load any root certificate` / `Invalid cert chain file` /
  `Handshaker factory creation failed` in the gRPC log: `grpc_cert`, `grpc_client_cert` or `grpc_client_key` holds
  something that is not PEM, typically a file path. Pass the file's content instead.
- **`INVALID_ARGUMENT`** from `CreateChannel` itself: half a client identity, or a client identity on a plaintext
  channel - the message says which.

## Keycloak authentication

`<ondewo/client/keycloak.h>` (header-only, next to `channel.h`) logs in to Keycloak, keeps the access token fresh
and attaches `authorization: Bearer <token>` to every call. It behaves exactly like the token providers of the other
ONDEWO SDKs (reference: the python SDKs' `ondewo/<api>/utils/keycloak.py`). The Keycloak fields live on the same
`ondewo::client::ClientConfig`:

| Field                   | Meaning                                                                                       |
|-------------------------|-----------------------------------------------------------------------------------------------|
| `keycloak_url`          | Keycloak base URL, the part before `/realms/<realm>`, e.g. `https://host/auth`                |
| `realm`                 | Realm, e.g. `ondewo-ccai-platform`                                                            |
| `client_id`             | The PUBLIC SDK client id, e.g. `ondewo-vtsi-cai-sdk-public` (no client secret exists)           |
| `username`              | Technical user of the password grant                                                          |
| `password`              | Its password - leave empty when you hand over an offline token                                |
| `token_expiration_in_s` | Optional: stop auto-refreshing this many seconds after the first token (default: never)       |
| `verify_ssl`            | Verify Keycloak's TLS certificate on the token request only (default `true`)                  |
| `refresh_token`         | A handed-off Keycloak OFFLINE refresh token, used INSTEAD of the password                     |

With a password the provider starts with one password grant (`grant_type=password`, `scope=offline_access`); with
`refresh_token` set it starts with one refresh grant and **never sends a password grant**, not even when the token
is refused - Keycloak's brute-force detection counts failed logins, and many processes sharing one technical user
would lock it. Prefer the offline token for anything that starts many processes.

The token endpoint is reached through a pluggable `KeycloakTransport`, so `keycloak.h` needs nothing beyond gRPC
and protobuf. The production transport is libcurl in `<ondewo/client/keycloak_curl.h>`; a consumer that includes it
links libcurl (`find_package(CURL REQUIRED)`, `target_link_libraries(app PRIVATE CURL::libcurl)`). Both headers use
C++ exceptions; `channel.h` alone still works with `-fno-exceptions`.

```cpp
#include <cstdlib>
#include <iostream>
#include <memory>

#include <ondewo/client/keycloak_curl.h>

#include "public-api.h"

int main() {
  ondewo::client::ClientConfig config;
  config.host = "vtsi.example.com";
  config.port = "443";
  config.keycloak_url = "https://vtsi.example.com/auth";
  config.realm = "ondewo-ccai-platform";
  config.client_id = "ondewo-vtsi-cai-sdk-public";
  config.username = "technical-user@example.com";
  const char* offline_token = std::getenv("ONDEWO_OFFLINE_TOKEN");
  config.refresh_token = offline_token != nullptr ? offline_token : "";  // or: config.password = ...

  std::shared_ptr<grpc::Channel> channel;
  const grpc::Status status = ondewo::client::CreateAuthenticatedChannel(
      config, ondewo::client::CurlKeycloakProviderOptions(), &channel);
  if (!status.ok()) {
    std::cerr << status.error_message() << '\n';  // never contains a password or a token
    return 1;
  }
  auto stub = ondewo::vtsi::Calls::NewStub(channel);  // every call now carries the bearer token
  return 0;
}
```

What the provider guarantees:

- **One provider per credential set.** `CreateAuthenticatedChannel` / `GetKeycloakTokenProvider` share one provider
  (one login) between every channel of the same credentials. It is keyed by a SHA-256 of the credential fields
  (never an address, never a raw value) and held weakly: it lives as long as a channel holds it.
- **Proactive refresh that survives every failure.** A background thread refreshes 30 s before the token expires. A
  failed refresh (network error, timeout, HTTP 5xx, a refused or malformed answer) never ends it: it retries with full
  jitter between 5 s and a ceiling that doubles up to 300 s, and resets after a success. One `WARNING` per failure,
  one `INFO` on recovery, through `KeycloakProviderOptions::log_sink` (default: `std::clog`).
- **The per-call path shares that state.** A token that is still valid is served while its refresh fails, no request
  is sent while a backoff runs, and concurrent calls are single-flight. Only an EXPIRED token fails a call - before it
  is sent, with the `KeycloakAuthenticationError` text in the status (gRPC 1.51 reports that as `UNAVAILABLE`).
- **Typed errors.** Every failure is a `KeycloakAuthenticationError` (its `cause()` holds the underlying exception);
  `CreateAuthenticatedChannel` turns a failed first login into `UNAUTHENTICATED` and a bad config into
  `INVALID_ARGUMENT`, and opens nothing.
- **No credential leaks.** `ToString()` renders a non-empty `password` / `refresh_token` as `***REDACTED***`; no log
  line, error message or registry key carries a password, a refresh token or an access token.
- **Validation.** `keycloak_url`, `realm` and `client_id` go together, and with them a `password` or a
  `refresh_token` is required; `ValidateConfig` returns `INVALID_ARGUMENT` otherwise. Without the three fields
  nothing changes: no provider, no header.
- A bearer token is never sent over a plaintext channel: `CreateAuthenticatedChannel` refuses
  `use_secure_channel = false` with Keycloak. To do it anyway (a local test server), build the channel with
  `CreateChannel` and add the header to each call with `AddKeycloakAuthorization(*provider, &context)`.
- `KeycloakTokenProvider::Stop()` / `Close()` (also run by the destructor) end the background refresh; the per-call
  path keeps working. Every timing constant and the clock, jitter and transport are `KeycloakProviderOptions`
  members, which is how the test suite runs without network or real sleeps.

## Regenerating the stubs

Generation runs entirely inside the `ondewo-cpp-proto-compiler` docker image, so no protoc, no gRPC plugin and
no network access are needed on the host once the image exists.

```shell
make build
```

That is the whole pipeline, and each step is also a target of its own:

1. `make update_submodules` - `git submodule update --init --recursive`
2. `make checkout_defined_submodule_versions` - check out the tags pinned in the Makefile's Variables chapter
3. `make build_compiler` - build `ondewo-cpp-proto-compiler:<version>` from the `ondewo-proto-compiler` submodule,
   tagged with the version pinned in `ONDEWO_PROTO_COMPILER_GIT_BRANCH` (never an implicit `:latest`)
4. `make generate_ondewo_protos` - run the image over the `.proto` tree
5. `make in_toolchain_build_library` - configure, compile and install the library with CMake inside the
   `toolchain.Dockerfile` image (`make build_library` does the same natively, on a machine that has the
   toolchain installed)

Step 4 is the contract with the compiler image, and it is a single `docker run`:

```shell
docker run --rm \
  --user "$(id -u):$(id -g)" \
  -e HOME=/tmp \
  -e TEMP_SRC_DIRECTORY=/tmp/ondewo-src \
  -e BUILD_DIRECTORY=/tmp/ondewo-build \
  -e INSTALL_DIRECTORY=/tmp/ondewo-install \
  -v "$(pwd)/ondewo-vtsi-api:/input-volume/ondewo-vtsi-api:ro" \
  -v "$(pwd)/CMakeLists.txt:/input-volume/CMakeLists.txt:ro" \
  -v "$(pwd)/ondewo-client-config.cmake.in:/input-volume/ondewo-client-config.cmake.in:ro" \
  -v "$(pwd)/client:/input-volume/client:ro" \
  -v "$(pwd):/output-volume" \
  ondewo-cpp-proto-compiler:5.15.7 ondewo-vtsi-api ondewo ondewo_vtsi_client
```

The three positional arguments are the proto root relative to the input volume, the sub-directory of that root
whose protos are the compilation entry points, and the CMake target / package / archive name. Imports are
resolved transitively, so `google/` must not be listed - the well-known types already inside `libprotobuf` are
excluded on purpose, since generating them again would break the link on duplicate symbols.

Notes on the volumes:

- The input volume holds only what the compiler reads, each piece mounted read-only: the proto tree, the two
  build files and the hand-written `client/` helper. It used to be the whole repository root, which fed the
  committed `public-api.h` back in - and the image uses an input `public-api.h` verbatim instead of generating
  one, so a `.proto` added upstream never reached the umbrella header (`ondewo/vtsi/call_configs.proto` was
  missing from it for exactly that reason). It also showed the root container everything else in the tree.
- The image copies the input volume into an internal scratch directory and compiles there, so the mounted
  `.proto` sources are never modified.
- In the output volume it deletes only what it owns - `api/`, `include/ondewo_vtsi_client/`,
  `lib/libondewo_vtsi_client.a` and `lib/cmake/ondewo_vtsi_client/` - so a proto that was renamed or
  deleted upstream leaves no orphan header behind, and nothing else in the repository is touched.
  `public-api.h` is wholly generated and is simply overwritten.
- `CMakeLists.txt` and `ondewo-client-config.cmake.in` are never overwritten once they exist. The versions used
  for the current build are written to `api/CMakeLists.txt.generated` and
  `api/ondewo-client-config.cmake.in.generated` instead, so you can diff and adopt them after a compiler bump.
- The container runs as your user, so everything it writes is owned by you and nothing needs `sudo`
  afterwards. The image's scripts default their scratch, build and install trees to the root-owned
  `/image-data`; the three `*_DIRECTORY` variables move them to `/tmp` inside the container.

There is no `-it` anywhere in the codegen invocation - it breaks every non-interactive caller with
`cannot attach stdin to a TTY-enabled container because stdin is not a terminal`. Keep it only for the
interactive `--entrypoint /bin/bash` debug command.

## Testing

```shell
make test
```

`make test` runs `check_stubs` and `check_build` on the host (they only read files) and then `unit_test`,
`smoke_test` and `publish_dry_run` inside the toolchain image, against the library `make build` installed.
Called on their own, those three run natively and need CMake, protobuf/gRPC and GoogleTest on the machine. CI
(`.github/workflows/ci.yml`) runs them natively on its Ubuntu 24.04 runner.

- `check_build` asserts that every `.proto` under `ondewo-vtsi-api/ondewo` produced a matching `.pb.h`.
- `smoke_test` writes a throwaway project that does `find_package(ondewo_vtsi_client CONFIG REQUIRED)`,
  includes `public-api.h` and links `ondewo::ondewo_vtsi_client`, then compiles and runs it. That is the
  one check that proves the exported CMake package, the umbrella header and the link line all work together
  the way a downstream application uses them.
- `publish_dry_run` builds the release archive and then consumes it: it extracts the tarball into a throwaway
  tree and builds `tests/package-consume` against nothing but that - `find_package()` is asserted to resolve
  inside the extracted archive, and the whole static library is forced into the link, so an incomplete archive
  fails here rather than after it has been published. It needs no credentials and uploads nothing, and CI runs
  it on every push.

The CTest suite also runs three script tests over the release automation: `test_release_notes.sh` (the
`RELEASE.md` headings and the anchored release-notes slice), `test_release_makefile_hygiene.sh` (no credential
on any argv) and `test_release_order.sh` (the release order below, and - behaviourally, against a stubbed
release and a fixture clone - that the devops-accounts clone is deleted before the release starts and on
every failure).

`tests/test_tls.cc` exercises `<ondewo/client/channel.h>` against real in-process gRPC servers with a PKI the
openssl CLI generates at test time (no key is committed): TLS, mutual TLS, a server refusing a client without a
certificate or with one from an unrelated CA, a wrong CA, the system trust store, a non-PEM CA, CRLF PEMs, server
name override and `[::1]` (skipped without IPv6 loopback), plus half a client identity, plaintext with an identity,
the insecure warning and the redaction - no PEM, key or config in any message. `make coverage` holds `client/` to
the same 100 % line floor as `tests/`.

## Release

`make ondewo_release` cuts a release; the version is `ONDEWO_VTSI_VERSION` in the Makefile and `RELEASE.md`
must carry its entry. There is no package registry for C++, so a release is a git tag, a GitHub release, and
the built archive attached to it. The steps, in this order (pinned by `tests/test_release_order.sh`):

1. **`spc`** refuses a version whose release branch or tag already exists locally.
2. **Credentials.** `GITHUB_GH_TOKEN` is read from `account_github.env` of the devops-accounts repo - from the
   clone named by `DEVOPS_ACCOUNT_DIR` when the caller (the release driver in `ondewo-vtsi-api`) provides one,
   otherwise from a fresh clone in a `mktemp -d` directory outside the repository. Our own clone is deleted
   right after the token is read, before anything else runs, and by a trap on every failure. The token only
   ever travels in the environment of the targets that use it - never on an argv, never into a build or test
   process, and never persisted: there is no `gh auth login`. `make -n ondewo_release` reads and clones
   nothing.
3. **`make release_preflight`** - read-only, before anything is built or pushed:
   - the host tools exist: docker (with a reachable daemon), make, git and perl;
   - `RELEASE.md` has a non-empty section headed exactly `## Release ONDEWO VTSI C++ Client <version>`;
   - GitHub accepts the token and it may push to this repository
     (`gh api repos/ondewo/ondewo-vtsi-client-cpp --jq .permissions.push` is `true`);
   - the version is neither a tag nor a `release/<version>` branch on origin (`git ls-remote --exit-code`) nor
     an existing GitHub release.
4. **Build and test gate:** stubs regenerated, the library built and the **full** `make test` run in the
   toolchain image - committed stubs, every `.proto` generated, the CTest suite, the package smoke test and
   `publish_dry_run`, which builds the release archive and consumes it after extraction. Nothing is committed
   before this passes.
5. **Commit and push:** `git diff --cached --quiet || git commit` (a real commit failure stops the release),
   `git push`, the `release/<version>` branch, the tag.
6. **GitHub release** with the `RELEASE.md` notes and the archive of step 4 attached (`make build_gh_release`,
   refuses empty notes): one `gh release create` with `ondewo_vtsi_client-<version>-linux-x86_64.tar.gz` and its
   `.sha256`. gh uploads both to a draft and publishes it only once they are attached, so a published release
   always carries its package. Nothing is compiled after the tag.
7. **`make release_verify`** - read-only: the tag is on origin, the release body is not empty, and the
   attached archive downloads and passes `sha256sum -c` (`tools/verify_release_asset.sh`).

The whole release runs on the releasing machine. No GitHub workflow builds or publishes anything, and GitHub
stores no credential: `.github/workflows/ci.yml` only tests and lints.

`make release_preflight` and `make release_verify` also run on their own with only `DEVOPS_ACCOUNT_DIR` set
(the release driver does this): every step that needs the token reads it from
`$DEVOPS_ACCOUNT_DIR/account_github.env` when `GITHUB_GH_TOKEN` is not already in the environment, into that
step's shell only.

**Host requirements:** docker, make, git and perl - nothing else. cmake and the C++ toolchain run in the
digest-pinned `toolchain.Dockerfile` image (`USE_DOCKER_TOOLCHAIN`, default `true`), so the published archive
is built on the same toolchain whichever machine cuts the release; the proto compiler runs in
`ondewo-cpp-proto-compiler:<version>`, and the GitHub CLI in the pinned `gh.Dockerfile` image (gh by version
and sha256, base by digest). Neither gh nor sha256sum is needed on the host.

| Target                   | What it does                                                                               |
| ------------------------ | ------------------------------------------------------------------------------------------ |
| `make release_preflight` | the read-only gate of step 3                                                               |
| `make build_package`     | stages the CMake install tree into `dist/<library>-<version>-<platform>.tar.gz` + `.sha256` |
| `make verify_package`    | extracts that archive and consumes it from an unrelated CMake project                     |
| `make publish_dry_run`   | both of the above - the credential-free packaging gate, part of `make test`               |
| `make build_gh_release`  | step 6: the GitHub release with the archive and its `.sha256` attached                    |
| `make release_verify`    | the read-only check of step 7                                                              |

If a release stops after the tag was pushed, `spc` refuses to run it again. Finish it from a checkout of the
tag: `make build test`, then `make build_gh_release release_verify` with `DEVOPS_ACCOUNT_DIR` naming a clone of
the devops-accounts repository. If a draft release for the version is still listed on GitHub, delete it first.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Commit messages follow
[Conventional Commits](https://www.conventionalcommits.org/) (`feat: …`, `fix(scope): …`, `docs: …`); do **not**
write the JIRA ticket prefix by hand - the `giticket` pre-commit hook reads it from the branch name and prepends
`[<ticket>]` on commit.

## License

Apache License 2.0 — see [LICENSE](LICENSE).

[//]: # (Generated with the ONDEWO proto compiler - see https://github.com/ondewo/ondewo-proto-compiler)
