FROM debian:trixie-slim
RUN apt-get update -qq \
 && apt-get install -qq -y --no-install-recommends dialog openssh-client python3 >/dev/null \
 && rm -rf /var/lib/apt/lists/*
