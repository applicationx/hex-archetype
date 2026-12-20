# Spring Boot 4.2 reference

What matters for projects from this archetype when going from 4.0 to 4.2. Sources are at the end.

## Versions

| Component | Before | Now |
| --- | --- | --- |
| Spring Boot | 4.0.6 | 4.2.1 |
| Spring Cloud | 2025.1.1 | 2026.0.1 |
| springdoc-openapi | 3.0.3 | 3.3.0 |
| Testcontainers | 1.21.3, pinned | managed by Spring Boot (2.0.5) |
| wiremock-spring-boot | 4.0.9 | 4.4.5 |
| Kafka image | 3.8.0 | 4.4.0 |
| Node | 24.11.1 | 24.24.0 |

Spring Cloud 2026.0 is built for Boot 4.2. Upgrade both together.

## Upgrade an existing generated project

1. Change the versions in the parent `pom.xml`. Remove the `testcontainers.version` property and the `testcontainers-bom` import.
2. Replace starters:

   | Old | New |
   | --- | --- |
   | `spring-boot-starter-web` | `spring-boot-starter-webmvc` |
   | `spring-boot-starter-oauth2-resource-server` | `spring-boot-starter-security-oauth2-resource-server` |
   | `spring-boot-starter-test` in `inbound-rest` | `spring-boot-starter-webmvc-test` and `spring-boot-starter-security-oauth2-resource-server-test` |
   | `spring-boot-starter-test` and `spring-kafka-test` in `inbound-kafka` | `spring-boot-starter-kafka-test` |

3. Rename Testcontainers artifacts and drop their versions: `postgresql` to `testcontainers-postgresql`, `kafka` to `testcontainers-kafka`, `junit-jupiter` to `testcontainers-junit-jupiter`.
4. Use `org.testcontainers.postgresql.PostgreSQLContainer`, which is no longer generic.
5. Add `spring-boot-http-converter` and `spring-boot-starter-jackson` to `client`. Without them, a non-web application using the Feign client fails at startup with `ClassNotFoundException: ...ClientHttpMessageConvertersCustomizer`.
6. Remove `management.endpoint.health.probes.enabled`. The probes are on by default since 4.0.
7. Add a `.gitignore`. Older generated projects lack one.
8. Run `mvn -B -ntp verify`. For custom properties, temporarily add `spring-boot-properties-migrator` with `runtime` scope and read the startup log.

## Behaviour changes to check

- `ProblemDetail.instance` is no longer set automatically.
- Forwarded headers are configured under `server.request.header.forwarded.*`. `server.forward-headers-strategy` is deprecated, and setting both stops startup. `X-Forwarded-Prefix` is ignored unless `use-prefix: true`, which on Tomcat requires `strategy: framework`.
- Tomcat sends relative redirects by default. Servlet properties moved to `server.tomcat.servlet.*`.
- Exceptions that become 5xx responses now appear in the `error` key of `http.server.requests`. Alerts on that key may fire more often.
- Request parameters nested more than five levels deep give a 400 response.
- Config Client retry uses Spring Framework's retry instead of Spring Retry.
- Feign sends nested `@SpringQueryMap` objects as nested parameters.
- `-DskipTests` no longer skips AOT processing of tests. Use `-Dmaven.test.skip`.
- Paketo images need `BP_SPRING_CLOUD_BINDINGS_DISABLED=true`. The archetype's `Dockerfile` is not affected.

## Write new code like this

- HTTP clients: `RestClient`, or the Feign client in `client`. `RestTemplate` and `TestRestTemplate` are deprecated.
- HTTP tests: `RestTestClient` with `@AutoConfigureRestTestClient`.
- JSON: Jackson 3, package `tools.jackson`. Annotations stay in `com.fasterxml.jackson.annotation`. Customize with `JsonMapperBuilderCustomizer`.
- Kafka JSON: `JacksonJsonSerializer` and `JacksonJsonDeserializer`.
- Mocks in Spring tests: `@MockitoBean`.
- Each technology has its own starter and a matching `-test` starter. If auto-configuration does not happen, look for a missing starter first. Flyway, for example, needs `spring-boot-starter-flyway`.

Worth knowing, not enabled by the archetype: `management.observations.conventions=open-telemetry`, shared OTLP settings under `management.opentelemetry.otlp.*`, `InetAddressFilter` against SSRF, `spring.datasource.connection-fetch=lazy`, and `spring.kafka.listener.await-async-results-on-stop`.

## Sources

- https://github.com/spring-projects/spring-boot/wiki/Spring-Boot-4.0-Migration-Guide
- https://github.com/spring-projects/spring-boot/wiki/Spring-Boot-4.1-Release-Notes
- https://github.com/spring-projects/spring-boot/wiki/Spring-Boot-4.2-Release-Notes
- https://github.com/spring-projects/spring-framework/wiki/Spring-Framework-7.1-Release-Notes
- https://github.com/spring-cloud/spring-cloud-release/wiki/Spring-Cloud-2026.0-Release-Notes
