# ${artifactId}

Hexagonal Spring Boot service generated from the `hexagonal-spring-boot-archetype` archetype.

**Modules**

- `domain`: domain model and rules.
- `application`: use cases and ports.
- `adapters/inbound-rest`: executable Spring Boot REST/OpenAPI service.
- `adapters/inbound-kafka`: executable Spring Boot Kafka listener service and event-to-client workflow example.
- `adapters/outbound-jpa`: JPA adapter.
- `webapp`: Node/Vite browser frontend.
- `client`: reusable OpenFeign HTTP client module plus a `tests` classifier JAR with DTO fixtures.
- `compose.yaml`: local development PostgreSQL and Kafka backing services.
- `Dockerfile`: runtime image for an executable Spring Boot service jar.
- `.github/workflows/deploy.yml`: AppX dev workflow that builds, tests, pushes an image through in-cluster BuildKit, and promotes the image tag in Git on `main`.
- `helm/${artifactId}/values.yaml`: app-local values consumed by Argo CD with the shared `appx-spring-boot` chart.
- `docs/KUBERNETES_CONFIG_SERVER.md`: AppX Config Server setup for Kubernetes deployments.
- `docs/APPX_DEV_DEPLOYMENT.md`: AppX k3s dev deployment setup for GitHub Actions, ARC runners, BuildKit, Argo CD, and the shared Helm chart.
- `docs/GATEWAY_INTEGRATION.md`: AI-oriented guide for adding this service behind `spring-gateway-base`.
- `docs/LOCAL_DEVELOPMENT.md`: local run guide for Spring Boot Docker Compose, PostgreSQL, Kafka, and OpenAPI.
- `docs/TESTING.md`: generated test strategy and integration-test guidance.
- `deploy/appx-spring-boot/values.yaml`: compatibility values example for the AppX shared Spring Boot Helm chart.

**Requirements**

- Java ${javaVersion}
- Maven 3.9.15+

**Build**

```bash
mvn -B -ntp verify
```

**Run App**

```bash
mvn -pl adapters/inbound-rest -am spring-boot:run
```

The `webapp` module builds the React frontend from `webapp/src/main/frontend`. The REST and Kafka services are separate Spring Boot processes.

For local development with PostgreSQL and Kafka backing services:

```bash
mvn -pl adapters/inbound-rest -am spring-boot:run -Dspring-boot.run.profiles=dev
mvn -pl adapters/inbound-kafka -am spring-boot:run -Dspring-boot.run.profiles=dev
```

The `dev` profile uses `spring-boot-docker-compose` and `compose.yaml` to start local PostgreSQL and Kafka. See `docs/LOCAL_DEVELOPMENT.md`.

**OpenAPI And Swagger UI**

The `adapters/inbound-rest` module uses `springdoc-openapi-starter-webmvc-ui` and OpenAPI annotations on REST endpoints and DTOs.

When the app is running:

- OpenAPI JSON: `http://localhost:8080/v3/api-docs`
- OpenAPI YAML: `http://localhost:8080/v3/api-docs.yaml`
- Swagger UI: `http://localhost:8080/swagger-ui.html`

Swagger UI includes an OAuth2 Authorize button for ZITADEL. Set `SWAGGER_UI_OAUTH_CLIENT_ID` for the browser client used by Swagger UI.

**REST Error Handling**

The REST adapter maps application and validation failures to RFC 9457 `ProblemDetail` responses through `RestExceptionHandler`.

Spring Framework 7.1 no longer fills in the `instance` field of `ProblemDetail`. Set it in the handler if clients need an identifier for the specific occurrence.

Typed application exceptions belong in `application`; HTTP status codes, problem titles, problem types, and response details belong in `adapters/inbound-rest`.

**OpenFeign Client**

The `client` module provides a Spring Cloud OpenFeign client interface:

```java
@EnableFeignClients(basePackageClasses = MyAppClient.class)
```

Set the target URL with:

```yaml
${artifactId}:
  client:
    url: http://localhost:8080
```

When Spring Cloud CircuitBreaker is enabled in the consuming app, OpenFeign calls are wrapped in circuit breakers. With `resilience4j-bulkhead` on the classpath, Spring Cloud CircuitBreaker also applies Resilience4j bulkheads.

The generated client includes registration and lookup methods:

- `POST /api/v1/customers`
- `GET /api/v1/customers/{customerId}`

It also attaches a test JAR so other services can reuse client DTO fixtures in their own tests.

**Kafka Inbound Adapter**

The application service publishes a `CustomerRegistered` domain event after durable customer registration. When Kafka is enabled, `CustomerRegisteredKafkaPublisher` in `adapters/inbound-rest` forwards that domain event to the `customer-registered-events` topic. `CustomerRegistrationKafkaListener` in `adapters/inbound-kafka` consumes the Kafka event, extracts the customer id, and uses the generated OpenFeign client to fetch the full customer payload from the REST API. Its integration test uses Testcontainers Kafka plus WireMock for the HTTP client edge.

Kafka listener startup is disabled by default so generated smoke tests and lightweight local runs do not require a broker. The `dev` profile enables it and starts local Kafka through Docker Compose. Enable it manually with:

```yaml
customer:
  registration:
    topic: customer-registered-events
    kafka:
      enabled: true
```

**Kubernetes Config Server**

The executable Java services are `adapters/inbound-rest` and `adapters/inbound-kafka`. Each includes Spring Cloud Config Client and imports the AppX Config Server by default when deployed with Kubernetes environment variables:

```yaml
env:
  - name: SPRING_PROFILES_ACTIVE
    value: kubernetes
  - name: CONFIG_SERVER_URL
    value: http://config-server.config-system.svc.cluster.local:8888
```

Put non-secret Kubernetes runtime config in `applicationx/spring-config` under `services/${artifactId}/`. Put secrets in Vault under `secret/config/${artifactId}/kubernetes`.

Use `helm/${artifactId}/values.yaml` when wiring the service into the AppX shared Spring Boot Helm chart. See `docs/APPX_DEV_DEPLOYMENT.md` for the GitHub Actions, BuildKit, Argo CD, and ARC runner setup, and `docs/KUBERNETES_CONFIG_SERVER.md` for the config-server setup.

**Testing**

Run the full test suite with `mvn -B -ntp verify`. Unit tests use `*Test.java`; integration tests use `*IT.java` and Maven Failsafe.

See `docs/TESTING.md` for module-specific test placement, Testcontainers guidance, and AssertJ assertion conventions.

The parent build preloads Mockito as a test JVM `-javaagent` for JDK 25 compatibility while preserving JaCoCo coverage arguments. Keep that setup in the parent POM instead of moving it into individual JUnit 5 tests.

For service-to-service HTTP tests, use WireMock by default. REST controllers should not initiate outbound service calls; Kafka-triggered workflows may call other services through the generated client module or an application outbound port, and those HTTP edges should be stubbed with WireMock in integration tests.

**Gateway User**

`spring-gateway-base` relays the authenticated actor or impersonated user token to downstream services as `Authorization: Bearer ...`. This service validates that JWT with Spring Security resource-server support. The REST adapter includes `/api/v1/customers/me` as a small example of reading the current gateway user from JWT claims.
