#!/bin/bash
set -euo pipefail

# Installation script for Gateway API migration
# This script installs Gateway API CRDs and NGINX Gateway Fabric

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Configuration
GATEWAY_API_VERSION="${GATEWAY_API_VERSION:-v1.2.0}"
NGINX_GATEWAY_FABRIC_VERSION="${NGINX_GATEWAY_FABRIC_VERSION:-1.5.0}"
NAMESPACE="${NAMESPACE:-nginx-gateway}"
CLUSTER_NAME="${CLUSTER_NAME:-prod-eks-cluster}"
REGION="${REGION:-us-east-1}"

echo -e "${GREEN}=== Gateway API Installation Script ===${NC}"
echo "Gateway API Version: ${GATEWAY_API_VERSION}"
echo "NGINX Gateway Fabric Version: ${NGINX_GATEWAY_FABRIC_VERSION}"
echo "Namespace: ${NAMESPACE}"
echo "Cluster: ${CLUSTER_NAME}"
echo ""

# Function to print status
print_status() {
    echo -e "${GREEN}[✓]${NC} $1"
}

print_error() {
    echo -e "${RED}[✗]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[!]${NC} $1"
}

# Check prerequisites
echo -e "${YELLOW}Checking prerequisites...${NC}"

if ! command -v kubectl &> /dev/null; then
    print_error "kubectl not found. Please install kubectl."
    exit 1
fi
print_status "kubectl found"

if ! command -v helm &> /dev/null; then
    print_error "helm not found. Please install helm."
    exit 1
fi
print_status "helm found"

# Verify cluster connection
if ! kubectl cluster-info &> /dev/null; then
    print_error "Cannot connect to Kubernetes cluster"
    exit 1
fi
print_status "Connected to Kubernetes cluster"

# Check if this is an IPv6 cluster
IPV6_ENABLED=$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}' | grep -q ':' && echo "true" || echo "false")
if [ "$IPV6_ENABLED" = "true" ]; then
    print_status "IPv6 cluster detected"
else
    print_warning "IPv4 cluster detected (IPv6 expected for this setup)"
fi

# Step 1: Install Gateway API CRDs
echo ""
echo -e "${YELLOW}Step 1: Installing Gateway API CRDs${NC}"

kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/${GATEWAY_API_VERSION}/standard-install.yaml

# Wait for CRDs to be established
echo "Waiting for CRDs to be established..."
kubectl wait --for=condition=Established crd/gatewayclasses.gateway.networking.k8s.io --timeout=60s
kubectl wait --for=condition=Established crd/gateways.gateway.networking.k8s.io --timeout=60s
kubectl wait --for=condition=Established crd/httproutes.gateway.networking.k8s.io --timeout=60s
kubectl wait --for=condition=Established crd/referencegrants.gateway.networking.k8s.io --timeout=60s

print_status "Gateway API CRDs installed successfully"

# Step 2: Create namespace
echo ""
echo -e "${YELLOW}Step 2: Creating namespace${NC}"
kubectl create namespace ${NAMESPACE} --dry-run=client -o yaml | kubectl apply -f -
print_status "Namespace ${NAMESPACE} ready"

# Step 3: Install NGINX Gateway Fabric using Helm
echo ""
echo -e "${YELLOW}Step 3: Installing NGINX Gateway Fabric${NC}"

# Add Helm repository
helm repo add nginx-stable https://helm.nginx.com/stable
helm repo update

# Install or upgrade NGINX Gateway Fabric
helm upgrade --install nginx-gateway-fabric nginx-stable/nginx-gateway-fabric \
  --namespace ${NAMESPACE} \
  --version ${NGINX_GATEWAY_FABRIC_VERSION} \
  --set nginxGateway.replicaCount=2 \
  --set nginxGateway.service.type=LoadBalancer \
  --set nginxGateway.service.annotations."service\.beta\.kubernetes\.io/aws-load-balancer-type"="external" \
  --set nginxGateway.service.annotations."service\.beta\.kubernetes\.io/aws-load-balancer-nlb-target-type"="ip" \
  --set nginxGateway.service.annotations."service\.beta\.kubernetes\.io/aws-load-balancer-scheme"="internet-facing" \
  --set nginxGateway.service.annotations."service\.beta\.kubernetes\.io/aws-load-balancer-ip-address-type"="dualstack" \
  --set nginxGateway.service.ipFamilies[0]="IPv6" \
  --set nginxGateway.service.ipFamilies[1]="IPv4" \
  --set nginxGateway.service.ipFamilyPolicy="PreferDualStack" \
  --wait \
  --timeout 5m

print_status "NGINX Gateway Fabric installed successfully"

# Step 4: Verify installation
echo ""
echo -e "${YELLOW}Step 4: Verifying installation${NC}"

# Check deployment
if kubectl rollout status deployment/nginx-gateway-fabric -n ${NAMESPACE} --timeout=2m; then
    print_status "NGINX Gateway Fabric deployment is ready"
else
    print_error "NGINX Gateway Fabric deployment failed"
    exit 1
fi

# Check service
SERVICE_TYPE=$(kubectl get svc nginx-gateway-fabric -n ${NAMESPACE} -o jsonpath='{.spec.type}')
if [ "$SERVICE_TYPE" = "LoadBalancer" ]; then
    print_status "LoadBalancer service created"
    
    echo "Waiting for LoadBalancer to be provisioned (this may take a few minutes)..."
    timeout=300
    elapsed=0
    while [ $elapsed -lt $timeout ]; do
        LB_HOSTNAME=$(kubectl get svc nginx-gateway-fabric -n ${NAMESPACE} -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo "")
        if [ -n "$LB_HOSTNAME" ]; then
            print_status "LoadBalancer provisioned: ${LB_HOSTNAME}"
            break
        fi
        sleep 10
        elapsed=$((elapsed + 10))
    done
    
    if [ $elapsed -ge $timeout ]; then
        print_warning "LoadBalancer provisioning timed out (this is normal for AWS NLB)"
    fi
else
    print_error "Service type is not LoadBalancer: ${SERVICE_TYPE}"
fi

# Check GatewayClass
if kubectl get gatewayclass nginx 2>/dev/null; then
    print_status "GatewayClass 'nginx' is available"
else
    print_warning "GatewayClass 'nginx' not found yet"
fi

# Step 5: Display next steps
echo ""
echo -e "${GREEN}=== Installation Complete ===${NC}"
echo ""
echo "Next steps:"
echo "1. Deploy Gateway resource:"
echo "   kubectl apply -f helm/nginx-gateway-fabric/templates/gateway.yaml"
echo ""
echo "2. Deploy HTTPRoute resources:"
echo "   kubectl apply -f helm/nginx-gateway-fabric/templates/httproute-*.yaml"
echo ""
echo "3. Or use ArgoCD:"
echo "   kubectl apply -f argocd/gateway-api-controller.yaml"
echo "   kubectl apply -f argocd/gateway-resources.yaml"
echo ""
echo "4. Monitor the deployment:"
echo "   kubectl get gateway,httproute -A"
echo "   kubectl logs -n ${NAMESPACE} -l app.kubernetes.io/name=nginx-gateway-fabric -f"
echo ""
echo "5. Get LoadBalancer endpoint:"
echo "   kubectl get svc nginx-gateway-fabric -n ${NAMESPACE}"
echo ""

# Display current resources
echo -e "${YELLOW}Current Gateway API resources:${NC}"
kubectl get gatewayclass -A
echo ""
kubectl get pods -n ${NAMESPACE}
echo ""
kubectl get svc -n ${NAMESPACE}
