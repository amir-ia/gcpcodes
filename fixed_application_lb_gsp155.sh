#!/bin/bash
set -euo pipefail

# ============================================================
# Google Cloud Skills Boost Lab: GSP155
# Set Up Application Load Balancers
# Efficient fixed script
#
# Usage:
#   ./fixed_application_lb_gsp155.sh
#
# Optional if your lab did not set default region/zone:
#   ./fixed_application_lb_gsp155.sh REGION ZONE
# Example:
#   ./fixed_application_lb_gsp155.sh us-central1 us-central1-a
# ============================================================

REGION="${1:-${REGION:-$(gcloud config get-value compute/region 2>/dev/null || true)}}"
ZONE="${2:-${ZONE:-$(gcloud config get-value compute/zone 2>/dev/null || true)}}"

if [[ -z "${REGION}" || "${REGION}" == "(unset)" || -z "${ZONE}" || "${ZONE}" == "(unset)" ]]; then
  echo "ERROR: Region/Zone not found."
  echo "Run the lab Task 1 first, for example:"
  echo "  gcloud config set compute/region <REGION>"
  echo "  gcloud config set compute/zone <ZONE>"
  echo "Or run:"
  echo "  ./fixed_application_lb_gsp155.sh <REGION> <ZONE>"
  exit 1
fi

echo "Using REGION=${REGION}"
echo "Using ZONE=${ZONE}"

gcloud config set compute/region "${REGION}" >/dev/null
gcloud config set compute/zone "${ZONE}" >/dev/null

# Resource names expected by the lab
TAG_WEB="network-lb-tag"
TAG_HEALTH="allow-health-check"

FIREWALL_WEB="www-firewall-network-lb"
FIREWALL_HEALTH="fw-allow-health-check"

TEMPLATE="lb-backend-template"
MIG="lb-backend-group"
ADDRESS="lb-ipv4-1"
HEALTH_CHECK="http-basic-check"
BACKEND_SERVICE="web-backend-service"
URL_MAP="web-map-http"
HTTP_PROXY="http-lb-proxy"
FORWARDING_RULE="http-content-rule"

echo "Cleaning previous load balancer resources if they exist..."

# Delete frontend/backend resources in dependency order
gcloud compute forwarding-rules delete "${FORWARDING_RULE}" --global -q >/dev/null 2>&1 || true
gcloud compute target-http-proxies delete "${HTTP_PROXY}" -q >/dev/null 2>&1 || true
gcloud compute url-maps delete "${URL_MAP}" -q >/dev/null 2>&1 || true
gcloud compute backend-services delete "${BACKEND_SERVICE}" --global -q >/dev/null 2>&1 || true
gcloud compute health-checks delete "${HEALTH_CHECK}" -q >/dev/null 2>&1 || true
gcloud compute addresses delete "${ADDRESS}" --global -q >/dev/null 2>&1 || true

# Delete MIG/template
gcloud compute instance-groups managed delete "${MIG}" --zone="${ZONE}" -q >/dev/null 2>&1 || true
gcloud compute instance-templates delete "${TEMPLATE}" -q >/dev/null 2>&1 || true

# Delete standalone web VMs from Task 2 if they exist
for VM in www1 www2 www3; do
  gcloud compute instances delete "${VM}" --zone="${ZONE}" -q >/dev/null 2>&1 || true
done

echo "Creating Task 2 web server instances..."

create_web_vm() {
  local VM_NAME="$1"

  gcloud compute instances create "${VM_NAME}" \
    --zone="${ZONE}" \
    --tags="${TAG_WEB}" \
    --machine-type=e2-small \
    --image-family=debian-11 \
    --image-project=debian-cloud \
    --metadata=startup-script="#!/bin/bash
apt-get update
apt-get install apache2 -y
service apache2 restart
echo '<h3>Web Server: ${VM_NAME}</h3>' | tee /var/www/html/index.html"
}

create_web_vm www1
create_web_vm www2
create_web_vm www3

echo "Creating firewall rule for Task 2 HTTP traffic..."

if gcloud compute firewall-rules describe "${FIREWALL_WEB}" >/dev/null 2>&1; then
  gcloud compute firewall-rules update "${FIREWALL_WEB}" \
    --target-tags="${TAG_WEB}" \
    --allow=tcp:80 >/dev/null
else
  gcloud compute firewall-rules create "${FIREWALL_WEB}" \
    --target-tags="${TAG_WEB}" \
    --allow=tcp:80 >/dev/null
fi

echo "Creating Application Load Balancer backend template..."

gcloud compute instance-templates create "${TEMPLATE}" \
  --region="${REGION}" \
  --network=default \
  --subnet=default \
  --tags="${TAG_HEALTH}" \
  --machine-type=e2-medium \
  --image-family=debian-11 \
  --image-project=debian-cloud \
  --metadata=startup-script='#!/bin/bash
apt-get update
apt-get install apache2 -y
a2ensite default-ssl
a2enmod ssl
vm_hostname="$(curl -H "Metadata-Flavor:Google" http://169.254.169.254/computeMetadata/v1/instance/name)"
echo "Page served from: $vm_hostname" | tee /var/www/html/index.html
systemctl restart apache2'

echo "Creating managed instance group..."

gcloud compute instance-groups managed create "${MIG}" \
  --template="${TEMPLATE}" \
  --size=2 \
  --zone="${ZONE}"

echo "Creating firewall rule for Google health checks..."

if gcloud compute firewall-rules describe "${FIREWALL_HEALTH}" >/dev/null 2>&1; then
  gcloud compute firewall-rules update "${FIREWALL_HEALTH}" \
    --network=default \
    --source-ranges=130.211.0.0/22,35.191.0.0/16 \
    --target-tags="${TAG_HEALTH}" \
    --rules=tcp:80 >/dev/null
else
  gcloud compute firewall-rules create "${FIREWALL_HEALTH}" \
    --network=default \
    --action=allow \
    --direction=ingress \
    --source-ranges=130.211.0.0/22,35.191.0.0/16 \
    --target-tags="${TAG_HEALTH}" \
    --rules=tcp:80 >/dev/null
fi

echo "Reserving global IPv4 address..."

gcloud compute addresses create "${ADDRESS}" \
  --ip-version=IPV4 \
  --global

LB_IP="$(gcloud compute addresses describe "${ADDRESS}" --format='get(address)' --global)"
echo "Load Balancer IP: ${LB_IP}"

echo "Creating health check, backend service, URL map, proxy, and forwarding rule..."

gcloud compute health-checks create http "${HEALTH_CHECK}" \
  --port=80

gcloud compute backend-services create "${BACKEND_SERVICE}" \
  --protocol=HTTP \
  --port-name=http \
  --health-checks="${HEALTH_CHECK}" \
  --global

gcloud compute backend-services add-backend "${BACKEND_SERVICE}" \
  --instance-group="${MIG}" \
  --instance-group-zone="${ZONE}" \
  --global

gcloud compute url-maps create "${URL_MAP}" \
  --default-service="${BACKEND_SERVICE}"

gcloud compute target-http-proxies create "${HTTP_PROXY}" \
  --url-map="${URL_MAP}"

gcloud compute forwarding-rules create "${FORWARDING_RULE}" \
  --address="${ADDRESS}" \
  --global \
  --target-http-proxy="${HTTP_PROXY}" \
  --ports=80

echo "Waiting for VMs and load balancer health checks..."
sleep 90

echo ""
echo "Task 2 VM instances:"
gcloud compute instances list --filter="name:(www1 www2 www3)"

echo ""
echo "Task 2 HTTP tests:"
for VM in www1 www2 www3; do
  IP="$(gcloud compute instances describe "${VM}" --zone="${ZONE}" --format='get(networkInterfaces[0].accessConfigs[0].natIP)')"
  echo "Testing ${VM}: http://${IP}"
  curl -m 10 "http://${IP}" || true
  echo ""
done

echo ""
echo "Backend health:"
gcloud compute backend-services get-health "${BACKEND_SERVICE}" \
  --global || true

echo ""
echo "Final Application Load Balancer test:"
echo "Open this URL in browser after 3-5 minutes if curl is not ready yet:"
echo "http://${LB_IP}/"
echo ""

curl -m 15 "http://${LB_IP}/" || true

echo ""
echo "Done. Now click 'Check my progress' for Task 2, Task 3, and Task 4."
