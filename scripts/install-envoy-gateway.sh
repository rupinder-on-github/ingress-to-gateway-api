#!/bin/bash
set -euo pipefail

# Installation script for Envoy Gateway
# This script installs Envoy Gateway alongside existing NGINX Ingress

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Configuration
ENVOY_GATEWAY_VERSION="${ENVOY_GATEWAY_VERSION:-v1.2.0}"
NAMESPACE="${NAMESPACE:-envoy-gateway-system}"
CLUSTER_NAME="${CLUSTER_NAME:-your-eks-cluster}"
REGION="${REGION:-us-east-1}"
ENVIRONMENT="${ENVIRONMENT:-test}"

echo -e "${GREEN}=== Envoy Gateway Installation Script ===${NC}"
echo "Version: ${ENVOY_GATEWAY_VERSION}"
echo "Namespace: ${NAMESPACE}"
echo "Cluster: ${CLUSTER_NAME}"
echo "Environment: ${ENVIRONMENT}"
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

print_info() {
    echo -e "${BLUE}[i]${NC} $1"
}

# Check prerequisites
echo -e "${YELLOW}Step 1: Checking prerequisites...${NC}"

if ! command -v kubectl &> /dev/null; then
    print_error "kubectl not found. Please install kubectl."
    exit 1
fi
print_status "kubectl found: $(kubectl version --client --short 2>/dev/null || kubectl version --client)"

if ! command -v helm &> /dev/null; then
    print_error "helm not found. Please install helm."
    exit 1
fi
print_status "helm found: $(helm version --short)"

# Verify cluster connection
if ! kubectl cluster-info &> /dev/null; then
    print_error "Cannot connect to Kubernetes cluster"
    exit 1
fi
print_status "Connected to Kubernetes cluster"

# Check if Gateway API CRDs are installed
echo ""
echo -e "${YELLOW}Step 2: Checking Gateway API CRDs...${NC}"
if kubectl get crd gateways.gateway.networking.k8s.io &>/dev/null; then
    print_status "Gateway API CRDs already installed"
else
    print_warning "Gateway API CRDs not found. Installing..."
    kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.2.0/standard-install.yaml
    kubectl wait --for=condition=Established crd/gateways.gateway.networking.k8s.io --timeout=60s
    print_status "Gateway API CRDs installed"
fi

# Check if NGINX Ingress exists (for comparison)
echo ""
echo -e "${YELLOW}Step 3: Checking existing setup...${NC}"
if kubectl get svc -n ingress-nginx ingress-nginx-controller &>/dev/null; then
    NGINX_LB=$(kubectl get svc -n ingress-nginx ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' || echo "N/A")
    print_status "NGINX Ingress Controller found: ${NGINX_LB}"
else
    print_warning "NGINX Ingress Controller not found (this is okay for new deployments)"
fi

# Add Helm repository
echo ""
echo -e "${YELLOW}Step 4: Adding Envoy Gateway Helm repository...${NC}"
helm repo add envoy-gateway https://gateway.envoyproxy.io/charts 2>/dev/null || true
helm repo update
print_status "Helm repository added and updated"

# Create namespace
echo ""
echo -e "${YELLOW}Step 5: Creating namespace...${NC}"
kubectl create namespace ${NAMESPACE} --dry-run=client -o yaml | kubectl apply -f -
print_status "Namespace ${NAMESPACE} ready"

# Check if we're using the local Helm chart or remote
if [ -d "./helm/envoy-gateway" ]; then
    CHART_PATH="./helm/envoy-gateway"
    print_info "Using local Helm chart: ${CHART_PATH}"
else
    CHART_PATH="envoy-gateway/gateway-helm"
    print_info "Using remote Helm chart: ${CHART_PATH}"
fi

# Install Envoy Gateway
echo ""
echo -e "${YELLOW}Step 6: Installing Envoy Gateway...${NC}"

VALUES_FILE="./helm/envoy-gateway/values.yaml"
ENV_VALUES_FILE="./helm/envoy-gateway/values-${ENVIRONMENT}.yaml"

if [ ! -f "${VALUES_FILE}" ]; then
    print_warning "Local values file not found. Installing with default values..."
    helm upgrade --install envoy-gateway ${CHART_PATH} \
      --namespace ${NAMESPACE} \
      --version ${ENVOY_GATEWAY_VERSION} \
      --wait \
      --timeout 5m
else
    print_info "Using values files: ${VALUES_FILE}, ${ENV_VALUES_FILE}"
    
    HELM_ARGS="--values ${VALUES_FILE}"
    if [ -f "${ENV_VALUES_FILE}" ]; then
        HELM_ARGS="${HELM_ARGS} --values ${ENV_VALUES_FILE}"
    fi
    
    helm upgrade --install envoy-gateway ${CHART_PATH} \
      --namespace ${NAMESPACE} \
      ${HELM_ARGS} \
      --set global.environment=${ENVIRONMENT} \
      --set global.clusterName=${CLUSTER_NAME} \
      --wait \
      --timeout 5m
fi

print_status "Envoy Gateway installed successfully"

# Verify installation
echo ""
echo -e "${YELLOW}Step 7: Verifying installation...${NC}"

# Check deployments
if kubectl rollout status deployment/envoy-gateway -n ${NAMESPACE} --timeout=2m 2>/dev/null; then
    print_status "Envoy Gateway controller deployment is ready"
else
    print_warning "Envoy Gateway controller deployment check timed out (may still be starting)"
fi

# Check GatewayClass
if kubectl get gatewayclass envoy-gateway &>/dev/null; then
    print_status "GatewayClass 'envoy-gateway' is available"
else
    print_warning "GatewayClass 'envoy-gateway' not found yet (may take a moment)"
fi

# Check Gateway
if kubectl get gateway -n ${NAMESPACE} envoy-gateway &>/dev/null; then
    GATEWAY_STATUS=$(kubectl get gateway envoy-gateway -n ${NAMESPACE} -o jsonpath='{.status.conditions[?(@.type=="Programmed")].status}' || echo "Unknown")
    if [ "${GATEWAY_STATUS}" = "True" ]; then
        print_status "Gateway 'envoy-gateway' is programmed and ready"
    else
        print_warning "Gateway status: ${GATEWAY_STATUS}"
    fi
else
    print_info "Gateway resource will be created when you deploy routes"
fi

# Get service details
echo ""
echo -e "${YELLOW}Step 8: Getting service details...${NC}"

# Check if Envoy proxy service exists
ENVOY_SERVICE=$(kubectl get svc -n ${NAMESPACE} -l gateway.envoyproxy.io/owning-gateway-namespace=${NAMESPACE} --no-headers 2>/dev/null | head -1 | awk '{print $1}' || echo "")

if [ -n "${ENVOY_SERVICE}" ]; then
    SERVICE_TYPE=$(kubectl get svc ${ENVOY_SERVICE} -n ${NAMESPACE} -o jsonpath='{.spec.type}')
    print_status "Envoy proxy service found: ${ENVOY_SERVICE} (Type: ${SERVICE_TYPE})"
    
    if [ "${SERVICE_TYPE}" = "NodePort" ]; then
        HTTP_NODEPORT=$(kubectl get svc ${ENVOY_SERVICE} -n ${NAMESPACE} -o jsonpath='{.spec.ports[?(@.name=="http")].nodePort}')
        HTTPS_NODEPORT=$(kubectl get svc ${ENVOY_SERVICE} -n ${NAMESPACE} -o jsonpath='{.spec.ports[?(@.name=="https")].nodePort}')
        print_info "HTTP NodePort: ${HTTP_NODEPORT}"
        print_info "HTTPS NodePort: ${HTTPS_NODEPORT}"
    elif [ "${SERVICE_TYPE}" = "LoadBalancer" ]; then
        LB_HOSTNAME=$(kubectl get svc ${ENVOY_SERVICE} -n ${NAMESPACE} -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo "Pending...")
        print_info "LoadBalancer hostname: ${LB_HOSTNAME}"
    fi
else
    print_info "Envoy proxy service will be created when Gateway is deployed"
fi

# Display next steps
echo ""
echo -e "${GREEN}=== Installation Complete ===${NC}"
echo ""
echo "Next steps:"
echo ""
echo "1. Create TargetGroupBinding resources:"
echo "   ${BLUE}kubectl apply -f manifests/targetgroupbinding-envoy.yaml${NC}"
echo "   (Update the file with your actual Target Group ARNs first)"
echo ""
echo "2. Verify Gateway and HTTPRoutes:"
echo "   ${BLUE}kubectl get gateway,httproute -A${NC}"
echo ""
echo "3. Check Envoy proxy pods:"
echo "   ${BLUE}kubectl get pods -n ${NAMESPACE} -l gateway.envoyproxy.io/owning-gateway-name=envoy-gateway${NC}"
echo ""
echo "4. View logs:"
echo "   ${BLUE}kubectl logs -n ${NAMESPACE} -l app.kubernetes.io/name=envoy-gateway -f${NC}"
echo ""
echo "5. Test endpoints (after DNS is configured):"
echo "   ${BLUE}curl -k https://dashboard-envoy-test.finfis.com/dashboard/${NC}"
echo ""
echo "6. Compare with NGINX Ingress:"
echo "   ${BLUE}./scripts/compare-nginx-envoy.sh${NC}"
echo ""

# Display current state
echo -e "${YELLOW}Current Gateway API resources:${NC}"
kubectl get gatewayclass,gateway,httproute -A 2>/dev/null || echo "No Gateway API resources found yet"
echo ""
kubectl get pods -n ${NAMESPACE}

echo ""
print_status "Envoy Gateway is ready for testing!"
