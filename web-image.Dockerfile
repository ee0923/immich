# Backend provenance labels are inherited; Web provenance is recorded separately.
ARG BASE_IMAGE
FROM ${BASE_IMAGE}
ARG WEB_SHA256
ARG WEB_COMMIT
ARG WEB_PATCH_SHA256
RUN rm -rf /build/www
COPY build /build/www
LABEL io.immich.web.artifact.sha256=$WEB_SHA256 \
      io.immich.web.kit.commit=$WEB_COMMIT \
      io.immich.web.patch.sha256=$WEB_PATCH_SHA256
