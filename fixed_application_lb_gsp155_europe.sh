#!/bin/bash
set -e

# ============================================================
# Google Cloud Skills Boost - GSP155
# Set Up Application Load Balancers
# Fresh lab script for:
#   REGION = europe-west1
#   ZONE   = europe-west1-b
# ============================================================

REGION="europe-west1"
ZONE="europe-west1-b"

echo "Setting default region and zone..."
gcloud config set compute/region "$REGION"
gcloud config set compute/zone "$ZONE"

echo "Creating Task 2 web server instances..."

gcloud compute instances create www1 \
  --zone="$ZONE" \
  --tags=network-lb-tag \
  --machine-type=e2-small \
  --image-family=debian-11 \
  --image-project=debian-cloud \
  --metadata=startup-script='#!/bin/bash
apt-get update
apt-get install apache2 -y
service apache2 restart
echo "<h3>Web Server: www1</h3>" | tee /var/www/html/index.html'

gcloud compute instances create www2 \
  --zone="$ZONE" \
  --tags=network-lb-tag \
  --machine-type=e2-small \
  --image-family=debian-11 \
  --image-project=debian-cloud \
  --metadata=startup-script='#!/bin/bash
apt-get update
apt-get install apache2 -y
service apache2 restart
echo "<h3>Web Server: www2</h3>" | tee /var/www/html/index.html'

gcloud compute instances create www3 \
  --zone="$ZONE" \
  --tags=network-lb-tag \
  --machine-type=e2-small \
  --image-family=debian-11 \
  --image-project=debian-cloud \
  --metadata=startup-script='#!/bin/bash
apt-get update
apt-get install apache2 -y
service apache2 restart
echo "<h3>Web Server: www3</h3>" | tee /var/www/html/index.html'

echo "Creating firewall rule for web servers..."
gcloud compute firewall-rules create www-firewall-network-lb \
  --target-tags network-lb-tag \
  --allow tcp:80

echo "Creating Application Load Balancer template..."
gcloud compute instance-templates create lb-backend-template \
  --region="$REGION" \
  --network=default \
  --subnet=default \
  --tags=allow-health-check \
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
gcloud compute instance-groups managed create lb-backend-group \
  --template=lb-backend-template \
  --size=2 \
  --zone="$ZONE"

echo "Creating health check firewall rule..."
gcloud compute firewall-rules create fw-allow-health-check \
  --network=default \
  --action=allow \
  --direction=ingress \
  --source-ranges=130.211.0.0/22,35.191.0.0/16 \
  --target-tags=allow-health-check \
  --rules=tcp:80

echo "Creating global static IP..."
gcloud compute addresses create lb-ipv4-1 \
  --ip-version=IPV4 \
  --global

LB_IP=$(gcloud compute addresses describe lb-ipv4-1 \
  --format="get(address)" \
  --global)

echo "Load Balancer IP: $LB_IP"

echo "Creating HTTP health check..."
gcloud compute health-checks create http http-basic-check \
  --port 80

echo "Creating backend service..."
gcloud compute backend-services create web-backend-service \
  --protocol=HTTP \
  --port-name=http \
  --health-checks=http-basic-check \
  --global

echo "Adding MIG backend..."
gcloud compute backend-services add-backend web-backend-service \
  --instance-group=lb-backend-group \
  --instance-group-zone="$ZONE" \
  --global

echo "Creating URL map..."
gcloud compute url-maps create web-map-http \
  --default-service web-backend-service

echo "Creating target HTTP proxy..."
gcloud compute target-http-proxies create http-lb-proxy \
  --url-map web-map-http

echo "Creating global forwarding rule..."
gcloud compute forwarding-rules create http-content-rule \
  --address=lb-ipv4-1 \
  --global \
  --target-http-proxy=http-lb-proxy \
  --ports=80

echo "Waiting for startup scripts and health checks..."
sleep 120

echo ""
echo "VM instances:"
gcloud compute instances list

echo ""
echo "Testing Task 2 web servers:"
for VM in www1 www2 www3; do
  IP=$(gcloud compute instances describe "$VM" \
    --zone="$ZONE" \
    --format="get(networkInterfaces[0].accessConfigs[0].natIP)")
  echo "Testing $VM: http://$IP"
  curl -m 10 "http://$IP" || true
  echo ""
done

echo ""
echo "Checking backend health:"
gcloud compute backend-services get-health web-backend-service \
  --global || true

echo ""
echo "Application Load Balancer URL:"
echo "http://$LB_IP/"
echo ""
echo "Testing load balancer:"
curl -m 20 "http://$LB_IP/" || true

echo ""
echo "DONE."
echo "If Task 4 is not ready yet, wait 3-5 minutes, open http://$LB_IP/ in browser, then click Check my progress."
