# syntax=docker/dockerfile:1
FROM nginx:1.27-alpine

# Remove default config/site.
RUN rm -f /etc/nginx/conf.d/default.conf

# Nginx config template (envsubst on container start). BACKEND_ORIGIN defaults
# to the compose service name; override for other topologies.
COPY nginx.conf.template /etc/nginx/templates/default.conf.template
COPY index.html app.js styles.css /usr/share/nginx/html/

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8080/ >/dev/null || exit 1
