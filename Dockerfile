
FROM ubuntu:18.04 AS build

ARG DEBIAN_FRONTEND="noninteractive"

# libsndfile decodes mp3 since 1.1.0; ubuntu 18.04 ships 1.0.28, so it is built from source
# (mpg123 1.25.10 from 18.04 is the minimum libsndfile accepts)
ARG LIBSNDFILE_VERSION=1.2.2

RUN apt-get update && \
    apt-get -y install \
        tzdata \
        build-essential \
        cmake \
        pkg-config \
        wget \
        ca-certificates \
        xz-utils \
        python3-minimal \
        ccache \
        libmpg123-dev \
        libmp3lame-dev \
        libasound2-dev \
        libboost-system-dev \
        libboost-filesystem-dev

RUN cd /tmp && \
    wget -q https://github.com/libsndfile/libsndfile/releases/download/${LIBSNDFILE_VERSION}/libsndfile-${LIBSNDFILE_VERSION}.tar.xz && \
    tar xf libsndfile-${LIBSNDFILE_VERSION}.tar.xz && \
    cd libsndfile-${LIBSNDFILE_VERSION} && \
    ./configure --prefix=/usr/local --disable-static --disable-full-suite \
        --disable-external-libs --disable-alsa --disable-sqlite && \
    grep -E "define HAVE_MPEG 1" src/config.h && \
    make -j"$(nproc)" && make install && ldconfig && \
    cd / && rm -rf /tmp/libsndfile-*

COPY ./src /src/src
COPY ./thirdparty /src/thirdparty
COPY ./CMakeLists.txt /src

# ccache in a build cache mount: a rebuild after a source change recompiles only the changed
# files (the heavy ones take 15-20 min each on a pi). -j2, not more: on a 1 GB pi two compilers
# already fill the memory
RUN --mount=type=cache,target=/root/.ccache \
    cd /src && \
    cmake -DCMAKE_CXX_COMPILER_LAUNCHER=ccache . && make -j2 && \
    ccache -s


FROM ubuntu:18.04

WORKDIR /opt/wavplayeralsa

RUN apt-get update && \
    apt-get install -y \
        libmpg123-0 \
        libmp3lame0 \
        libasound2 \
        libboost-system1.65.1 \
        libboost-filesystem1.65.1 && \
    rm -rf /var/lib/apt/lists/*

COPY --from=build /usr/local/lib/libsndfile.so* /usr/local/lib/
RUN ldconfig

COPY --from=build /src/wavplayeralsa ./

EXPOSE 80
EXPOSE 9002

ENTRYPOINT ["./wavplayeralsa", "-d", "/wav_files", "--http_listen_port", "80", "--ws_listen_port", "9002"]
