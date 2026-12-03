# Build stage: compile the jar with the project wrapper (Java 21 inside the container)
FROM eclipse-temurin:21-jdk AS build
WORKDIR /app
COPY mvnw pom.xml ./
COPY .mvn .mvn
RUN chmod +x mvnw && ./mvnw -q -B dependency:go-offline
COPY src src
RUN ./mvnw -q -B -DskipTests clean package

# Runtime stage: only the jar, on a Java 21 runtime
FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=build /app/target/perf-app-0.0.1-SNAPSHOT.jar app.jar
EXPOSE 8080
# Default profile is in-memory H2. Set SPRING_PROFILES_ACTIVE=mysql (and MYSQL_* variables) to use RDS.
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
