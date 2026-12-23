FROM eclipse-temurin:21-jdk AS build
WORKDIR /src
COPY . .
RUN chmod +x gradlew && ./gradlew bootJar --no-daemon

FROM eclipse-temurin:21-jre
COPY --from=build /src/build/libs/*-SNAPSHOT.jar /app.jar
USER nobody
ENTRYPOINT ["java", "-jar", "/app.jar"]