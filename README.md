# veirahub-deploy

Runs [VeiraHub](https://github.com/Codeveira/veirahub) with Docker Compose:
the hub and its Postgres.

```sh
cp .env.example .env              # fill it in
make up-release                   # or `make up` to build from ../veirahub
make admin-create USERNAME=rescue # the emergency admin; prints its authenticator secret
```

The hub listens on `127.0.0.1:8500` and must be reached over HTTPS: put a
reverse proxy with TLS in front of it, at the address in
`VEIRAHUB_PUBLIC_URL`. Back up with `make backup`, and keep
`VEIRAHUB_MASTER_KEY` with the backups.
