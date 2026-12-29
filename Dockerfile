# syntax=docker/dockerfile:1
FROM python:3.12-slim AS docs
WORKDIR /docs
ENV PIP_DISABLE_PIP_VERSION_CHECK=1
COPY mkdocs.yml requirements-docs.txt ./
COPY docs ./docs
RUN pip install --no-cache-dir -r requirements-docs.txt \
    && mkdocs build --strict --site-dir /docs-site

FROM nginx:1.30.9-alpine AS runtime
COPY deploy/nginx.conf /etc/nginx/conf.d/default.conf
COPY website/ /usr/share/nginx/html/
COPY --from=docs /docs-site/ /usr/share/nginx/html/docs/
EXPOSE 80
HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
  CMD wget -q -O - http://127.0.0.1/healthz >/dev/null \
      && wget -q -O - http://127.0.0.1/docs/ >/dev/null || exit 1
