FROM eclipse-temurin:21-jre AS jre

FROM node:20-slim

COPY --from=jre /opt/java/openjdk /opt/java/openjdk
ENV JAVA_HOME=/opt/java/openjdk
ENV PATH="${JAVA_HOME}/bin:${PATH}"

RUN npm install -g firebase-tools

WORKDIR /firebase

COPY firebase.json .firebaserc firestore.rules database.rules.json ./

EXPOSE 4000 8080 9000

CMD ["firebase", "emulators:start", "--project", "demo-project"]
