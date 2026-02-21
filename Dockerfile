FROM python:3.11-slim

ENV ANSIBLE_CONFIG=/work/ansible.cfg

RUN apt-get update \
 && apt-get install -y --no-install-recommends openssh-client git sshpass \
 && rm -rf /var/lib/apt/lists/*

RUN pip install --no-cache-dir ansible passlib

WORKDIR /work

COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod +x /usr/local/bin/docker-entrypoint.sh

ENTRYPOINT ["docker-entrypoint.sh"]
