#!/bin/bash
set -e

# ============================================================
# Google Cloud Skills Boost Lab:
# Set Up Network Load Balancers
# Fixed script for Task 2: Create multiple web server instances
# ============================================================

ZONE="us-central1-a"
MACHINE_TYPE="e2-small"
TAG="network-lb-tag"
FIREWALL_RULE="www-firewall-network-lb"

echo "Using zone: ${ZONE}"

# Optional: set default zone for the active project
gcloud config set compute/zone "${ZONE}"

echo "Deleting existing www1/www2/www3 if they already exist..."
for VM in www1 www2 www3; do
  if gcloud compute instances describe "$VM" --zone="$ZONE" >/dev/null 2>&1; then
    gcloud compute instances delete "$VM" --zone="$ZONE" -q
  fi
done

echo "Creating web server instances with Debian 12..."

gcloud compute instances create www1 \
  --zone="${ZONE}" \
  --tags="${TAG}" \
  --machine-type="${MACHINE_TYPE}" \
  --image-family=debian-12 \
  --image-project=debian-cloud \
  --metadata=startup-script='#!/bin/bash
apt-get update
apt-get install apache2 -y
service apache2 restart
echo "<h3>Web Server: www1</h3>" | tee /var/www/html/index.html'

gcloud compute instances create www2 \
  --zone="${ZONE}" \
  --tags="${TAG}" \
  --machine-type="${MACHINE_TYPE}" \
  --image-family=debian-12 \
  --image-project=debian-cloud \
  --metadata=startup-script='#!/bin/bash
apt-get update
apt-get install apache2 -y
service apache2 restart
echo "<h3>Web Server: www2</h3>" | tee /var/www/html/index.html'

gcloud compute instances create www3 \
  --zone="${ZONE}" \
  --tags="${TAG}" \
  --machine-type="${MACHINE_TYPE}" \
  --image-family=debian-12 \
  --image-project=debian-cloud \
  --metadata=startup-script='#!/bin/bash
apt-get update
apt-get install apache2 -y
service apache2 restart
echo "<h3>Web Server: www3</h3>" | tee /var/www/html/index.html'

echo "Creating or updating firewall rule for HTTP traffic..."

if gcloud compute firewall-rules describe "${FIREWALL_RULE}" >/dev/null 2>&1; then
  gcloud compute firewall-rules update "${FIREWALL_RULE}" \
    --target-tags="${TAG}" \
    --allow=tcp:80
else
  gcloud compute firewall-rules create "${FIREWALL_RULE}" \
    --target-tags="${TAG}" \
    --allow=tcp:80
fi

echo "Waiting 60 seconds for Apache startup scripts to finish..."
sleep 60

echo "Instances:"
gcloud compute instances list --filter="name~'www[1-3]'"

echo "Testing HTTP responses..."
for VM in www1 www2 www3; do
  IP=$(gcloud compute instances describe "$VM" \
    --zone="$ZONE" \
    --format='get(networkInterfaces[0].accessConfigs[0].natIP)')
  echo "Testing $VM at http://$IP"
  curl -m 10 "http://$IP" || true
  echo ""
done

echo "Done. Now click 'Check my progress' in the lab."
