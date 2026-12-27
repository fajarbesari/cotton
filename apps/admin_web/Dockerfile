# syntax=docker/dockerfile:1
FROM nginx:1.27-alpine AS build
WORKDIR /site
COPY index.html ./
COPY assets/ ./assets/
COPY docker/fingerprint.sh /tmp/
RUN sh /tmp/fingerprint.sh /site

FROM nginx:1.27-alpine

# Remove the default config and pages.
RUN rm -rf /etc/nginx/conf.d/default.conf /usr/share/nginx/html/*

# Nginx config template (envsubst on container start). BACKEND_ORIGIN has to be
# set by compose, for example http://backend:3000.
COPY nginx.conf.template /etc/nginx/templates/default.conf.template
COPY --from=build /site/ /usr/share/nginx/html/

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8080/healthz >/dev/null || exit 1
