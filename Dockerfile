FROM alpine:latest

# git reads/writes its global config here; the folder is mounted from your
# keystore so identity and signing settings survive container rebuilds.
ENV GIT_CONFIG_GLOBAL=/root/.config/git/config

RUN apk add --no-cache git openssh-client openssh-keygen

COPY ./internal/scripts/setup-git.sh /scripts/setup-git.sh
RUN chmod +x /scripts/setup-git.sh && mkdir -p /projects

WORKDIR /projects

CMD ["/bin/ash"]
