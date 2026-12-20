---
name: hexagonal-spring-boot
description: Create and extend Spring Boot 4.2 services with the AppX hexagonal Maven archetype (domain, application, REST, Kafka, JPA, client and React modules). Use when starting a new Spring Boot or Java backend service, when adding features to a project generated from hexagonal-spring-boot-archetype, or when upgrading such a project to a newer Spring Boot version.
---

# Hexagonal Spring Boot

Generate new services from the archetype instead of writing the module structure by hand. The generated project builds, passes its tests, and contains a complete example (`Customer`) to copy patterns from and then replace.

Stack: Java 25, Spring Boot 4.2.1, Spring Cloud 2026.0.1, Maven 3.9.15+, PostgreSQL, Kafka, React/Vite.

## 1. Decide whether it fits

Good fit: a service with its own business rules, a REST API and a relational database, optionally Kafka. Poor fit: a small script, a pure gateway, or a reactive (WebFlux) service. Say so and suggest something simpler.

Work out three values from the request, and ask only if the domain itself is unclear:

| Value | Rule | Example |
| --- | --- | --- |
| artifactId | kebab-case | `order-service` |
| package | lowercase, names the domain | `com.appx.orders` |
| groupId | `com.appx` unless told otherwise | `com.appx` |

## 2. Generate

Docker must be running, because the integration tests start PostgreSQL and Kafka. The script path is relative to this skill's directory.

```bash
scripts/generate.sh --artifact-id order-service --package com.appx.orders --output ~/github
```

It picks Java 25 and Maven through `mise`, fetches the archetype from Nexus, generates the project and runs `mvn verify`. Continue only when it prints `Project ready`.

| Problem | Action |
| --- | --- |
| 401 from `maven.appx-labs.com` | The login in `~/.m2/settings.xml` is wrong. Export `NEXUS_APPX_PASSWORD`, or use `--local` |
| `The desired archetype does not exist` | Same causes as above, or the version is not published |
| No Nexus access | `--local`, from a checkout of `applicationx/hex-archetype` |
| `Could not find a valid Docker environment` | Start Docker, then run `mvn verify` in the project |

Never write a Nexus password into a file or a command line.

## 3. Module rules

```text
inbound-rest  ─┐                  ┌─ outbound-jpa
               ├─> application ──>│
inbound-kafka ─┘        │         └─ (ports implemented by outbound adapters)
                        v
                     domain
client: standalone, used by other services and by inbound-kafka
webapp: React frontend, no Java
```

| Module | Contains | Must not contain |
| --- | --- | --- |
| `domain` | Records, value objects, invariants, domain events | Spring, JPA, HTTP, Kafka |
| `application` | Use cases, `port.in`, `port.out`, commands, exceptions | Spring, controllers, entities |
| `adapters/inbound-rest` | Controllers, DTOs, error mapping, security, bean wiring | Business rules, calls to other services |
| `adapters/inbound-kafka` | Listeners, messages; may call REST services through a client | Business rules |
| `adapters/outbound-jpa` | Entities, Spring Data repositories, port implementations | HTTP, Kafka |
| `client` | Feign interface and DTOs for other services | Dependencies on other modules here |

`inbound-rest` and `inbound-kafka` are two separate applications. Beans are created explicitly in `inbound-rest`'s `ApplicationWiringConfig`, because `application` has no Spring annotations.

## 4. Replace the example with the real domain

Work from the inside out and run the module's tests after each step.

1. `domain`: aggregate, id, value objects, events. Validate in record constructors.
2. `application`: one interface per use case in `port.in`, outbound interfaces in `port.out`, then the service. Test with in-memory fakes, not mocks.
3. `adapters/outbound-jpa`: entity, repository, converter, adapter implementing the port.
4. `adapters/inbound-rest`: DTOs, converter, controller, exception mapping to `ProblemDetail`, and the beans in `ApplicationWiringConfig`.
5. `client`: the same paths and payloads as the controller. Rename `MyAppClient`.
6. `adapters/inbound-kafka`: message, converter, listener.
7. `webapp`: replace the example calls in `src/api.ts` and `src/App.tsx`.

Then search for leftovers, including YAML, tests and docs:

```bash
grep -rniE 'customer|MyApp' . --include=*.java --include=*.yml --include=*.yaml --include=*.ts --include=*.tsx --include=*.md
```

Details that are easy to miss:

- The example files lie directly in the root package directory although their `package` line is deeper. Put new files in the directory that matches their package, and move the example files as you replace them.
- The topic name and `customer.registration.*` properties occur in both applications' `application.yml` and `application-dev.yml`, in the listener, in the publisher and in the Kafka test.
- `spring.json.trusted.packages` and `spring.json.value.default.type` contain full Java names. Update them when the message class moves.
- If Kafka is not needed, remove `adapters/inbound-kafka` from the parent `<modules>`, delete it, and remove the publisher and `spring-boot-starter-kafka` from `inbound-rest` and Kafka from `compose.yaml`. The `client` module can stay.

## 5. Before production

The archetype gives a working starting point, not a finished production setup. Raise these with the user:

- The schema is created with `ddl-auto: update`. Add migrations with `spring-boot-starter-flyway` and switch to `validate`.
- The default profile uses in-memory H2. Deployed environments need a real datasource.
- The Helm values point metrics at `/actuator/prometheus`, but the endpoint is not active: `micrometer-registry-prometheus` is missing, only `health` and `info` are exposed by default, and `SecurityConfig` requires a token.
- Events are sent to Kafka after the database save without an outbox, so an event can be lost if the process stops in between.
- The listener calls the REST API without a token, while the API requires one. Add service authentication before relying on that flow.

## 6. Finish

`mvn -B -ntp verify` must pass in the whole project. Then follow the generated docs when relevant: `docs/LOCAL_DEVELOPMENT.md`, `docs/TESTING.md`, `docs/APPX_DEV_DEPLOYMENT.md`, `docs/GATEWAY_INTEGRATION.md`, `docs/KUBERNETES_CONFIG_SERVER.md`.

For Spring Boot 4 specifics, or when upgrading a project generated earlier, read [references/spring-boot-4.2.md](references/spring-boot-4.2.md). Much older advice and training data describes Spring Boot 3 and is wrong here.
