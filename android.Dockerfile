FROM node:24.22.1-bookworm-slim@sha256:be8204d4bd327363357f532187b752ff62759c31bedf98e9e18fc08c9cbd605c AS node
FROM rust:1.99.1-slim-bookworm@sha256:f2c004e3d2d8b547e8cf7ffbc29205385f4e71d23e53e4e383065db5e9f822cd AS rust
FROM eclipse-temurin:21-jdk-noble@sha256:dc333cdac241f073941f043792f2a2f9b790bfe7cd98ef2843c08880986708de
ENV DEBIAN_FRONTEND=noninteractive ANDROID_HOME=/opt/android-sdk ANDROID_SDK_ROOT=/opt/android-sdk \
    RUSTUP_HOME=/usr/local/rustup CARGO_HOME=/usr/local/cargo RUSTUP_TOOLCHAIN=1.99.1 \
    PUB_CACHE=/opt/pub-cache CI=true FLUTTER_SUPPRESS_ANALYTICS=true DART_SUPPRESS_ANALYTICS=true \
    CARGO_BUILD_JOBS=2 CMAKE_BUILD_PARALLEL_LEVEL=2
ENV PATH=/opt/flutter/bin:/usr/local/cargo/bin:/opt/android-sdk/cmdline-tools/pinned/bin:/opt/android-sdk/platform-tools:${PATH}
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules /usr/local/lib/node_modules
COPY --from=rust /usr/local/rustup /usr/local/rustup
COPY --from=rust /usr/local/cargo /usr/local/cargo
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl git python3 unzip xz-utils zip patch clang libclang-dev cmake ninja-build pkg-config libssl-dev libglu1-mesa libgtk-3-0 \
    && rm -rf /var/lib/apt/lists/* \
    && ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx
RUN curl --fail --location --retry 4 https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.47.2-stable.tar.xz -o /tmp/flutter.tar.xz \
    && echo '447878859d01ca9bfdb99a85f245af07ed8a15fedcd9d189c4749e8e92d1f185  /tmp/flutter.tar.xz' | sha256sum -c - \
    && tar -xJf /tmp/flutter.tar.xz -C /opt && rm /tmp/flutter.tar.xz \
    && git config --global --add safe.directory /opt/flutter \
    && flutter config --no-analytics && dart --disable-analytics \
    && flutter precache --android --linux
RUN curl --fail --location --retry 4 https://dl.google.com/android/repository/commandlinetools-linux-15859902_latest.zip -o /tmp/sdk.zip \
    && echo '4e4c464f145a7512b57d088ac6c278c03c9eea610886b35a5e0804e74eedf583  /tmp/sdk.zip' | sha256sum -c - \
    && mkdir -p /opt/android-sdk/cmdline-tools && unzip -q /tmp/sdk.zip -d /tmp/sdk \
    && mv /tmp/sdk/cmdline-tools /opt/android-sdk/cmdline-tools/pinned && rm -rf /tmp/sdk /tmp/sdk.zip \
    && yes | sdkmanager --licenses >/dev/null
RUN sdkmanager 'platform-tools' 'platforms;android-36' 'build-tools;36.0.0' 'ndk;28.2.13676358' 'cmake;3.22.1' \
    && npm install --global @openapitools/openapi-generator-cli@2.42.0 \
    && rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
# Prefetch the upstream-pinned generator with bounded retries; npm's downloader fails on transient 429s.
RUN mkdir -p /usr/local/lib/node_modules/@openapitools/openapi-generator-cli/versions \
    && curl --fail --location --retry 5 --retry-delay 15 --max-time 180 \
      https://repo.maven.apache.org/maven2/org/openapitools/openapi-generator-cli/7.26.0/openapi-generator-cli-7.26.0.jar \
      -o /usr/local/lib/node_modules/@openapitools/openapi-generator-cli/versions/7.26.0.jar \
    && echo '1760050094997b9cc790cc1350be095f15da8c08a996b184d3eadc4ccda5e35e  /usr/local/lib/node_modules/@openapitools/openapi-generator-cli/versions/7.26.0.jar' | sha256sum -c -
WORKDIR /source
