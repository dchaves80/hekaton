FROM debian:12-slim
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends nginx-full jq curl openssl sudo tmux nano certbot procps >/dev/null && useradd -m -s /bin/bash ana && echo "ana:ana" | chpasswd && usermod -aG sudo ana
ENV LANG=C.UTF-8
