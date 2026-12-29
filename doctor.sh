#!/usr/bin/env bash
# Checks a VeiraHub deployment's .env and host before `make up` or
# `make up-release`, and says what's wrong: `make doctor`. Changes nothing.
set -u
cd "$(dirname "$0")" || exit 1

fails=0
warns=0
ok()   { printf '  ok    %s\n' "$1"; }
warn() { printf '  WARN  %s\n' "$1"; warns=$((warns + 1)); }
fail() { printf '  FAIL  %s\n' "$1"; fails=$((fails + 1)); }

# The value .env gives name, "" if none (the last line wins, like compose).
env_get() {
	[ -f .env ] || return 0
	grep -E "^[[:space:]]*$1=" .env | tail -n 1 | sed -E "s/^[[:space:]]*$1=//; s/^[\"']//; s/[\"']$//"
}

echo "Tools"
if command -v docker >/dev/null 2>&1; then ok "docker: $(docker --version | head -n 1)"; else fail "docker isn't installed"; fi
if docker compose version >/dev/null 2>&1; then ok "docker compose: $(docker compose version --short 2>/dev/null)"; else fail "docker compose (v2) isn't available"; fi
if docker info >/dev/null 2>&1; then ok "the Docker daemon answers"; else fail "the Docker daemon doesn't answer (is it running, and may this user use it?)"; fi
# json-file, Docker's default, keeps every log line unless told a size:
# the containers' logs then fill the disk in the end.
if [ "$(docker info --format '{{.LoggingDriver}}' 2>/dev/null)" = json-file ] &&
	! grep -qs '"max-size"' /etc/docker/daemon.json "${XDG_CONFIG_HOME:-$HOME/.config}/docker/daemon.json"; then
	warn "Docker keeps container logs without a size limit (json-file, no max-size): put {\"log-opts\": {\"max-size\": \"10m\", \"max-file\": \"5\"}} in /etc/docker/daemon.json and restart Docker"
fi

echo ".env"
if [ ! -f .env ]; then
	fail ".env is missing: cp .env.example .env && chmod 600 .env, then fill it in"
else
	ok ".env exists"
	# It holds the database password (and keys): other users of the host
	# needn't read it.
	case "$(stat -c %a .env 2>/dev/null)" in
	*[0-7][1-7] | *[1-7][0-7]) warn ".env can be read by other users of this host (it holds passwords and keys): chmod 600 .env" ;;
	esac
	pw="$(env_get POSTGRES_PASSWORD)"
	case "$pw" in
	"") fail "POSTGRES_PASSWORD is empty" ;;
	change-me-before-first-run) fail "POSTGRES_PASSWORD is still the example's" ;;
	*[!A-Za-z0-9]*) warn "POSTGRES_PASSWORD has characters other than letters and digits: it goes into a URL, where / @ # : ? break it" ;;
	*) if [ ${#pw} -lt 12 ]; then warn "POSTGRES_PASSWORD is shorter than 12 characters"; else ok "POSTGRES_PASSWORD is set"; fi ;;
	esac
	key="$(env_get VEIRAHUB_MASTER_KEY)"
	if [ -z "$key" ]; then
		if [ -n "$(env_get VEIRAHUB_MASTER_KEY_SEAL_URL)" ]; then
			if [ -n "$(env_get VEIRAHUB_MASTER_KEY_SEAL_SECRET)" ]; then ok "the master key comes from Veira Seal"; else fail "VEIRAHUB_MASTER_KEY_SEAL_SECRET is empty (project/env/NAME)"; fi
		else
			fail "VEIRAHUB_MASTER_KEY is empty, and no Veira Seal is set to read it from (openssl rand -hex 32)"
		fi
	elif ! printf '%s' "$key" | grep -Eq '^[0-9a-fA-F]{64}$'; then
		fail "VEIRAHUB_MASTER_KEY isn't 64 hex characters (openssl rand -hex 32)"
	else
		ok "VEIRAHUB_MASTER_KEY is set (keep a copy with the backups: without it they can't be read)"
	fi
	url="$(env_get VEIRAHUB_PUBLIC_URL)"
	case "$url" in
	"") fail "VEIRAHUB_PUBLIC_URL is empty: the hub's https:// address" ;;
	*/) fail "VEIRAHUB_PUBLIC_URL ends in /: leave it out" ;;
	https://*) ok "VEIRAHUB_PUBLIC_URL is $url" ;;
	*) fail "VEIRAHUB_PUBLIC_URL must be an https:// address" ;;
	esac
	# The hub is reached over HTTPS through a reverse proxy (its port is
	# bound to 127.0.0.1), whose address is all it sees unless told to
	# trust the proxy's X-Forwarded-For.
	case "$(env_get VEIRAHUB_TRUST_PROXY_HOPS)" in
	""|0) warn "VEIRAHUB_TRUST_PROXY_HOPS is unset: the login limit and the audit log see only the proxy's address (one person's failed logins lock everyone out); set it to 1" ;;
	*) ok "VEIRAHUB_TRUST_PROXY_HOPS is $(env_get VEIRAHUB_TRUST_PROXY_HOPS)" ;;
	esac
	tag="$(env_get IMAGE_TAG)"
	if [ "${tag:-latest}" = latest ]; then warn "IMAGE_TAG is latest: pin a version (e.g. v0.75.0) so an upgrade is a choice"; else ok "IMAGE_TAG is $tag"; fi
fi

mt="$(env_get VEIRAHUB_METRICS_TOKEN)"
if [ -n "$mt" ] && [ ${#mt} -lt 16 ]; then fail "VEIRAHUB_METRICS_TOKEN is shorter than 16 characters: the server won't start (openssl rand -hex 32)"; fi

echo "Compose"
if docker compose config -q >/dev/null 2>&1; then ok "docker-compose.yml and .env resolve"; else fail "docker compose config fails: run it to see why"; fi

# A running stack: is the hub's database role a superuser (installs from
# before the non-superuser role)?
if [ -n "$(docker compose ps -q postgres 2>/dev/null)" ]; then
	echo "Database"
	super="$(docker compose exec -T postgres psql -U veirahub -d veirahub -Atc "SELECT rolsuper FROM pg_roles WHERE rolname = current_user" 2>/dev/null || true)"
	case "$super" in
	t) warn "veirahub is the database's superuser: back up, stop everything but postgres, and run ./drop-db-superuser.sh" ;;
	f) ok "veirahub isn't a database superuser" ;;
	*) warn "couldn't ask the database whether veirahub is a superuser" ;;
	esac
fi

if [ -f .env ] && command -v curl >/dev/null 2>&1; then
	echo "Published image (make up-release)"
	tag="$(env_get IMAGE_TAG)"
	tag="${tag:-latest}"
	token="$(curl -fsS "https://ghcr.io/token?scope=repository:codeveira/veirahub:pull" 2>/dev/null | sed -n 's/.*"token":"\([^"]*\)".*/\1/p')"
	if [ -z "$token" ]; then
		warn "ghcr.io/codeveira/veirahub isn't public: docker login ghcr.io before make up-release (make up builds it here instead)"
	else
		code="$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $token" \
			-H 'Accept: application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.list.v2+json, application/vnd.docker.distribution.manifest.v2+json' \
			"https://ghcr.io/v2/codeveira/veirahub/manifests/$tag")"
		if [ "$code" = 200 ]; then ok "ghcr.io/codeveira/veirahub:$tag is published"; else fail "ghcr.io/codeveira/veirahub:$tag isn't there (HTTP $code)"; fi
	fi
fi

echo
if [ "$fails" -gt 0 ]; then
	echo "$fails problem(s), $warns warning(s): fix the problems before starting."
	exit 1
fi
echo "No problems, $warns warning(s)."
