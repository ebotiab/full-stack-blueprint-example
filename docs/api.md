# API

## Reference

The API describes itself. While `make dev` runs, the interactive reference is at
http://127.0.0.1:8000/docs: every route, its parameters and its responses, with a button to try
each one. In production it is at `/docs` of the API's address.

## The contract

`backend/openapi.json` is the API's [OpenAPI](https://www.openapis.org) schema, generated from the
code and committed with it. The visor's types (`frontend/src/api/schema.d.ts`) are generated
from that file. After changing a route:

```bash
make types
```

The CI fails when the committed schema or the visor's types do not match the code, so the
reference never falls behind.

## Check that it is up

```bash
curl http://127.0.0.1:8000/api/healthz
```

<!-- Describe here the resources of the API and how they relate, with examples of typical calls. -->
