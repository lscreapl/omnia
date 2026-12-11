# Build from the repository root: docker build -f Server/Dockerfile -t omnia-server .
FROM swift:6.3-noble AS build
WORKDIR /src
COPY Packages ./Packages
COPY Server ./Server
WORKDIR /src/Server
RUN swift build -c release --static-swift-stdlib \
 && cp "$(swift build -c release --show-bin-path)/omnia-server" /omnia-server

FROM ubuntu:noble
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates libcurl4 libxml2 tzdata \
 && rm -rf /var/lib/apt/lists/* && useradd -r -u 1000 omnia && mkdir /data && chown omnia /data
COPY --from=build /omnia-server /usr/local/bin/omnia-server
USER omnia
ENV OMNIA_HOST=0.0.0.0 OMNIA_PORT=8080 OMNIA_DATA=/data
VOLUME /data
EXPOSE 8080
CMD ["omnia-server"]
