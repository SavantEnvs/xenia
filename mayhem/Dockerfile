# syntax=docker/dockerfile:1.7
#
# Commit image for xenia (Xbox 360 emulator). Builds the fuzz harnesses in mayhem/harnesses against
# xenia's own sources (xenia-base, vfs, gpu ucode/texture/trace code, kernel xdbf, cpu lzx).
#
#   DOCKER_BUILDKIT=1 docker build -f mayhem/Dockerfile --build-arg COMMIT=$(git rev-parse HEAD) -t xenia .
FROM ghcr.io/savantenvs/base:20261023

ARG COMMIT
ARG REPO_URL
ARG SOURCE_DATE_EPOCH
ARG SANITIZER_FLAGS
ARG COVERAGE_FLAGS=
ARG MAYHEM_JOBS=

# xenia's third_party libraries are git submodules (not in the checkout). The ones these sources
# need are fetched once here, pinned to the exact submodule commit upstream records and checked by
# sha256, into /opt/toolchains/deps/<name>-<commit7>/src (SPEC §6.2 item 19), so mayhem/build.sh
# runs offline. They are header-only or compiled from source by build.sh.
USER root
RUN set -eu; \
    fetch() { name=$1 repo=$2 rev=$3 sum=$4; \
      d=/opt/toolchains/deps/${name}-$(printf %.7s "$rev"); mkdir -p "$d/src"; \
      curl -fsSL --retry 5 -o /tmp/dep.tgz "https://github.com/${repo}/archive/${rev}.tar.gz"; \
      echo "${sum}  /tmp/dep.tgz" | sha256sum -c -; \
      tar -xzf /tmp/dep.tgz --strip-components=1 -C "$d/src"; rm -f /tmp/dep.tgz; \
      ln -sfn "$d/src" "/opt/toolchains/deps/${name}"; }; \
    fetch fmt          fmtlib/fmt                 27e3c0fe9b5dc99f339637ec2ea7efae5b945ab8 fa53f51d531aa4f0b56de827b75218ea669da6c87991a8ba32adf3939c6cb432; \
    fetch utfcpp       xenia-project/utfcpp       f295c4b9a1f4db635164ab4defc3938049152a3c 56cf34251ad3d99fe1b9ad6a9c2243e8a061557adaf6b957f17e4d1acac18421; \
    fetch date         HowardHinnant/date         9ea5654c1206e19245dc21d8a2c433e090c8c3f5 fbb3c858f870a98653bd0a8366df2be78eb74fbeb0633230701dbd491ed44491; \
    fetch cxxopts      jarro2783/cxxopts          48e265dc4b347d3178e4458de81704e0d88047b2 ea7c6fa6ee2912ab07f19f3c15f419a4021f37d63fe1db088a18b257add8b7e9; \
    fetch cpptoml      skystrife/cpptoml          fededad7169e538ca47e11a9ee9251bc361a9a65 7bd5ce29434cc24ed8fc87093f031124cd33a84858b309855a0b5dc3f72e0bd5; \
    fetch xxhash       Cyan4973/xxHash            4c881f796d6af27ef7d9c48f87817da0d3d75dc1 b7157f2bfccea90c4119d6419ede5b564e0ec9d257199885e8cf3996c59c0b95; \
    fetch disruptorplus xenia-project/disruptorplus 5787e9cb7551c8c79cf9ce14f7be860dc907e9a4 a50d29e27793343640ea3553d3ebe75c6ca667f41afde14986a4d1a7dfa3b19f; \
    fetch snappy       xenia-project/snappy       303cd2c64c62c579a8592236f723b611afd3bc15 6e7dedd3bd8c148b6bf201391eb21262f2efc0dc1d028dc899b0082665b63bcf; \
    fetch SDL2         libsdl-org/SDL             55b03c7493a7abed33cf803d1380a40fa8af903f a726e31f8ad9443a2a9a649f12751442d8ca5ea78a84fde14f760c81706b4127; \
    fetch catch        catchorg/Catch2            62fd660583d3ae7a7886930b413c3c570e89786c ec5dd61955aaaa0340a119a059e4bacb763554f677fca3a24a24cce37a48f5ed; \
    chmod -R a+rX /opt/toolchains/deps

USER mayhem
WORKDIR /mayhem
COPY --chown=2000:2000 . /mayhem

RUN if [ -x /opt/mayhem/ccache/prefill ]; then /opt/mayhem/ccache/prefill bash mayhem/build.sh; \
    else bash mayhem/build.sh; fi

RUN if [ -f mayhem/test.sh ]; then bash mayhem/test.sh; else echo "no mayhem/test.sh"; fi

LABEL org.opencontainers.image.source="${REPO_URL}" \
      org.opencontainers.image.revision="${COMMIT}" \
      rlenv.tier="commit" \
      rlenv.source_date_epoch="${SOURCE_DATE_EPOCH}" \
      rlenv.user="mayhem"

USER mayhem
WORKDIR /mayhem
