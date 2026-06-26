#!/bin/bash
# =============================================================================
# mongodb_setup.sh — runs on first boot of the dedicated MongoDB EC2 instance.
# Installs MongoDB 8.0, binds it to all interfaces (the SG already restricts
# access to the backend SG only), and initiates a single-node replica set so
# the application's transactions work.
# =============================================================================
set -euxo pipefail

# --- MongoDB 8.0 yum repository ---
cat > /etc/yum.repos.d/mongodb-org-8.0.repo <<'EOF'
[mongodb-org-8.0]
name=MongoDB Repository
baseurl=https://repo.mongodb.org/yum/amazon/2/mongodb-org/8.0/x86_64/
gpgcheck=1
enabled=1
gpgkey=https://pgp.mongodb.com/server-8.0.asc
EOF

yum install -y mongodb-org

# --- Discover this host's private IP via IMDSv2 ---
TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" \
  -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
PRIVATE_IP=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" \
  http://169.254.169.254/latest/meta-data/local-ipv4)

# --- Configure mongod: bind to all interfaces + enable replica set ---
sed -i 's/^\(\s*\)bindIp:.*/\1bindIp: 0.0.0.0/' /etc/mongod.conf
if ! grep -q '^replication:' /etc/mongod.conf; then
  printf '\nreplication:\n  replSetName: rs0\n' >> /etc/mongod.conf
fi

systemctl enable mongod
systemctl start mongod

# --- Wait for mongod to accept connections, then initiate the replica set ---
for i in $(seq 1 30); do
  if mongosh --quiet --eval 'db.runCommand({ ping: 1 })' >/dev/null 2>&1; then
    break
  fi
  sleep 2
done

mongosh --quiet --eval "
  try {
    rs.status().ok;
  } catch (e) {
    rs.initiate({ _id: 'rs0', members: [{ _id: 0, host: '${PRIVATE_IP}:27017' }] });
  }
" >> /var/log/mongodb_setup.log 2>&1

echo "mongodb_setup.sh complete (rs host ${PRIVATE_IP}:27017)" >> /var/log/mongodb_setup.log
