#!/usr/bin/env bash
# Generate and verify a hexagonal Spring Boot project from the AppX archetype.
set -euo pipefail

ARCHETYPE_VERSION="1.0.0-SNAPSHOT"
JAVA_TOOL="java@25"
MAVEN_TOOL="maven@3.9.16"
SNAPSHOTS_URL="https://nexus.appx-labs.com/repository/maven-snapshots/"
MIRROR_URL="https://maven.appx-labs.com/"

usage() {
  cat <<'USAGE'
Usage: generate.sh --artifact-id ID --package PKG [options]

  --artifact-id ID          Project and directory name, e.g. order-service
  --package PKG             Root Java package, e.g. com.appx.orders
  --group-id ID             Maven groupId (default: com.appx)
  --version V               Project version (default: 0.1.0-SNAPSHOT)
  --output DIR              Parent directory for the project (default: current directory)
  --archetype-version V     Archetype version (default: 1.0.0-SNAPSHOT)
  --local                   Build the archetype from this repository and use Maven Central only.
                            Needs a checkout of hex-archetype, but no Nexus access.
  --skip-verify             Do not run "mvn verify" in the generated project

Nexus login comes from ~/.m2/settings.xml. If NEXUS_APPX_PASSWORD is set it is used instead,
with NEXUS_APPX_USERNAME (default: appx).
USAGE
}

die() { echo "generate.sh: $*" >&2; exit 1; }

artifact_id="" package="" group_id="com.appx" version="0.1.0-SNAPSHOT" output="$PWD" local_build=false verify=true
while [ $# -gt 0 ]; do
  case "$1" in
    --artifact-id|--package|--group-id|--version|--output|--archetype-version)
      [ $# -ge 2 ] || die "$1 needs a value"
      case "$1" in
        --artifact-id) artifact_id="$2" ;;
        --package) package="$2" ;;
        --group-id) group_id="$2" ;;
        --version) version="$2" ;;
        --output) output="$2" ;;
        --archetype-version) ARCHETYPE_VERSION="$2" ;;
      esac
      shift 2 ;;
    --local) local_build=true; shift ;;
    --skip-verify) verify=false; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; die "unknown option: $1" ;;
  esac
done

[[ "$artifact_id" =~ ^[a-z][a-z0-9]*(-[a-z0-9]+)*$ ]] || die "--artifact-id must be kebab-case, e.g. order-service"
[[ "$package" =~ ^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$ ]] || die "--package must be a lowercase Java package, e.g. com.appx.orders"
mkdir -p "$output"
output="$(cd "$output" && pwd)"
project="$output/$artifact_id"
[ ! -e "$project" ] || die "$project already exists"

# Pinned through mise when available, otherwise whatever is on PATH (the project's enforcer checks it).
if command -v mise >/dev/null; then
  mvn_cmd=(env -u JAVA_HOME mise exec "$JAVA_TOOL" "$MAVEN_TOOL" -- mvn -B -ntp)
elif command -v mvn >/dev/null; then
  mvn_cmd=(mvn -B -ntp)
else
  die "neither mise nor mvn found; install Java 25 and Maven 3.9.15+"
fi

tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

# archetype:generate runs outside any project, where Maven only knows Central with snapshots disabled.
cat > "$tmp/global.xml" <<XML
<settings>
  <profiles>
    <profile>
      <id>appx-archetype</id>
      <repositories>
        <repository>
          <id>nexus-snapshots</id>
          <url>$SNAPSHOTS_URL</url>
          <releases><enabled>false</enabled></releases>
          <snapshots><enabled>true</enabled><updatePolicy>always</updatePolicy></snapshots>
        </repository>
      </repositories>
    </profile>
  </profiles>
  <activeProfiles><activeProfile>appx-archetype</activeProfile></activeProfiles>
</settings>
XML

settings=(-gs "$tmp/global.xml")
if $local_build; then
  repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
  grep -qs '<artifactId>hexagonal-spring-boot-archetype</artifactId>' "$repo/pom.xml" \
    || die "--local must run from a checkout of hex-archetype"
  echo '<settings/>' > "$tmp/user.xml"
  settings=(-s "$tmp/user.xml")
  (cd "$repo" && "${mvn_cmd[@]}" "${settings[@]}" clean install)
elif [ -n "${NEXUS_APPX_PASSWORD:-}" ]; then
  export NEXUS_APPX_PASSWORD NEXUS_APPX_USERNAME="${NEXUS_APPX_USERNAME:-appx}"
  cat > "$tmp/user.xml" <<XML
<settings>
  <servers>
    <server>
      <id>nexus</id>
      <username>\${env.NEXUS_APPX_USERNAME}</username>
      <password>\${env.NEXUS_APPX_PASSWORD}</password>
    </server>
  </servers>
  <mirrors><mirror><id>nexus</id><mirrorOf>*</mirrorOf><url>$MIRROR_URL</url></mirror></mirrors>
</settings>
XML
  settings+=(-s "$tmp/user.xml")
fi

(cd "$output" && "${mvn_cmd[@]}" "${settings[@]}" archetype:generate \
  -DarchetypeGroupId=com.appx \
  -DarchetypeArtifactId=hexagonal-spring-boot-archetype \
  -DarchetypeVersion="$ARCHETYPE_VERSION" \
  -DgroupId="$group_id" \
  -DartifactId="$artifact_id" \
  -Dversion="$version" \
  -Dpackage="$package" \
  -DinteractiveMode=false) \
  || die "generation failed. On 401 or 'archetype does not exist', check the Nexus login or use --local."

if $verify; then
  (cd "$project" && "${mvn_cmd[@]}" "${settings[@]}" verify)
fi
echo "Project ready: $project"
