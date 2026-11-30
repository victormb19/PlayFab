# Shared CI image for Unity UPM packages.
#
# It carries the Unity editor, the whole pipeline (/opt/upm-ci) and an empty
# Unity project template, so any package repo can be packed, tested, validated
# and published with a single `docker run` and no per-repo tooling.
#
# Build context is .github/ci/ -- see docker/build.sh.
ARG UNITY_VERSION=6000.5.7f1
ARG UNITY_IMAGE_TAG=ubuntu-${UNITY_VERSION}-base-3
FROM unityci/editor:${UNITY_IMAGE_TAG}

ARG UNITY_VERSION=6000.5.7f1
ARG NODE_MAJOR=20
ARG DOTNET_CHANNEL=9.0

LABEL org.opencontainers.image.title="unity-upm-ci" \
      org.opencontainers.image.description="Unity ${UNITY_VERSION} + UPM package pipeline (pack, test, validate, publish)"

ENV DEBIAN_FRONTEND=noninteractive \
    UNITY_VERSION=${UNITY_VERSION} \
    UPM_CI_HOME=/opt/upm-ci \
    DOTNET_ROOT=/opt/dotnet \
    DOTNET_CLI_TELEMETRY_OPTOUT=1 \
    DOTNET_NOLOGO=1 \
    DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1 \
    PATH=/opt/upm-ci:/opt/dotnet:/opt/dotnet-tools:${PATH}

# jq drives the manifest/config plumbing; the JRE and .NET SDK are for the
# Sonar scanner, preinstalled here so no CI run pays for downloading them.
RUN apt-get update -q \
    && apt-get install -y -q --no-install-recommends \
        ca-certificates curl git gnupg jq openjdk-17-jre-headless tar unzip xvfb \
    && curl -fsSL "https://deb.nodesource.com/setup_${NODE_MAJOR}.x" | bash - \
    && apt-get install -y -q --no-install-recommends nodejs \
    && curl -fsSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh \
    && bash /tmp/dotnet-install.sh --channel "${DOTNET_CHANNEL}" --install-dir "${DOTNET_ROOT}" \
    && rm /tmp/dotnet-install.sh \
    && "${DOTNET_ROOT}/dotnet" tool install dotnet-sonarscanner --tool-path /opt/dotnet-tools \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

COPY scripts/ /opt/upm-ci/
COPY unity-assets/ /opt/upm-ci/assets/
COPY unity-project-template/ /opt/upm-ci/unity-project-template/

# The template is version-agnostic; pin it to the editor this image ships so
# Unity never tries to upgrade the project on open.
RUN printf 'm_EditorVersion: %s\n' "${UNITY_VERSION}" \
        > /opt/upm-ci/unity-project-template/ProjectSettings/ProjectVersion.txt \
    && chmod +x /opt/upm-ci/pipeline.sh /opt/upm-ci/make-project.sh /opt/upm-ci/stages/*.sh

ENTRYPOINT []
WORKDIR /workspace
CMD ["pipeline.sh"]
