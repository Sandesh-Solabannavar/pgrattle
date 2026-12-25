# PostgreSQL with Python, Node and the client libraries, for ../clients.sh. It needs the network only while it is built.
FROM postgres:18.7
RUN apt-get update && apt-get install -y --no-install-recommends python3-venv nodejs npm && rm -rf /var/lib/apt/lists/*
WORKDIR /clients
COPY requirements.txt package.json package-lock.json ./
RUN python3 -m venv /venv && /venv/bin/pip install --no-cache-dir -r requirements.txt && npm ci --ignore-scripts --no-audit --no-fund
COPY . .
ENV PATH="/venv/bin:$PATH"
