FROM gradle:8.14.3-jdk21 AS build
WORKDIR /home/gradle/project
COPY --chown=gradle:gradle build.gradle settings.gradle ./
COPY --chown=gradle:gradle src ./src
RUN gradle --no-daemon bootJar
FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=build /home/gradle/project/build/libs/landmarks.jar /app/landmarks.jar
USER 10001
ENTRYPOINT ["java","-Xmx240m","-XX:ActiveProcessorCount=2","-Djava.awt.headless=true","-jar","/app/landmarks.jar"]
