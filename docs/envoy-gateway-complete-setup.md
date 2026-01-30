# Envoy Gateway Complete Setup Guide

End-to-end guide for testing and deploying Envoy Gateway on AWS EKS IPv6 cluster with NodePort + TargetGroupBinding.

## Table of Contents

1. [Prerequisites](#prerequisites)
2. [Installation Steps](#installation-steps)
3. [TargetGroupBinding Setup](#targetgroupbinding-setup)
4. [Testing & Validation](#testing--validation)
5. [ArgoCD Integration](#argocd-integration)
6. [Production Migration](#production-migration)
7. [Troubleshooting](#troubleshooting)

---

## Prerequisites

### Cluster Requirements
- ✅ AWS EKS cluster (IPv6 dual-stack)
- ✅ Gateway API CRDs installed (v1.2.0+)
- ✅ AWS Load Balancer Controller installed
- ✅ kubectl configured with cluster access
- ✅ Helm 3.x installed

### Current Setup
- NGINX Ingress Controller (running)
- NodePort service with TargetGroupBinding (IP mode)
- NLB managed separately (Terraform/CloudFormation)
- OpenTelemetry → Grafana Cloud

### Networking
- NLB with Target Groups created
- Security groups configured
- DNS records ready for test hostnames

---

## Installation Steps

### Step 1: Verify Prerequisites

```bash
# Check cluster connection
kubectl cluster-info

# Verify Gateway API CRDs
kubectl get crd | grep gateway.networking.k8s.io

# Expected output:
# gatewayclasses.gateway.networking.k8s.io
# gateways.gateway.networking.k8s.io
# httproutes.gateway.networking.k8s.io
# referencegrants.gateway.networking.k8s.io

# If not installed:
kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.2.0/standard-install.yaml
```

### Step 2: Install Envoy Gateway Using Helm

**Option A: Using Installation Script (Recommended)**

```bash
# Make sure you're in the project root
cd /path/to/gateWayAPI

# Run installation script
ENVIRONMENT=test CLUSTER_NAME=your-eks-cluster ./scripts/install-envoy-gateway.sh
```

**Option B: Manual Helm Installation**

```bash
# Add Helm repository
helm repo add envoy-gateway https://gateway.envoyproxy.io/charts
helm repo update

# Install using local Helm chart
helm upgrade --install envoy-gateway ./helm/envoy-gateway \
  --namespace envoy-gateway-system \
  --create-namespace \
  --values ./helm/envoy-gateway/values.yaml \
  --values ./helm/envoy-gateway/values-test.yaml \
  --set global.environment=test \
  --set global.clusterName=your-eks-cluster \
  --wait \
  --timeout 5m
```

### Step 3: Verify Installation

```bash
# Check controller deployment
kubectl get pods -n envoy-gateway-system
# Expected: envoy-gateway pod in Running state

# Check GatewayClass
kubectl get gatewayclass
# Expected: envoy-gateway GatewayClass with ACCEPTED=True

# Check Gateway
kubectl get gateway -n envoy-gateway-system
# Expected: envoy-gateway Gateway (may not exist yet until routes are deployed)

# Check controller logs
kubectl logs -n envoy-gateway-system -l app.kubernetes.io/name=envoy-gateway
```

### Step 4: Verify Envoy Proxy Service

```bash
# After Gateway is created, check for Envoy proxy service
kubectl get svc -n envoy-gateway-system

# Look for service with type NodePort
# Expected output:
# NAME                  TYPE       CLUSTER-IP     EXTERNAL-IP   PORT(S)
# envoy-envoy-gateway   NodePort   172.20.x.x     <none>        80:32080/TCP,443:32443/TCP

# Verify NodePorts
kubectl get svc envoy-envoy-gateway -n envoy-gateway-system \
  -o jsonpath='{.spec.ports[*].nodePort}'
# Expected: 32080 32443 (or your configured ports)
```

---

## TargetGroupBinding Setup

### Step 1: Create AWS Target Groups

**Option A: AWS CLI**

```bash
# Set your VPC ID
VPC_ID="vpc-xxxxx"

# Create HTTPS Target Group
aws elbv2 create-target-group \
  --name envoy-gateway-https-test \
  --protocol TCP \
  --port 32443 \
  --vpc-id ${VPC_ID} \
  --target-type ip \
  --ip-address-type dualstack \
  --health-check-enabled \
  --health-check-protocol HTTP \
  --health-check-path /ready \
  --health-check-port 19001 \
  --health-check-interval-seconds 30 \
  --healthy-threshold-count 2 \
  --unhealthy-threshold-count 3

# Save the ARN from output
HTTPS_TG_ARN="arn:aws:elasticloadbalancing:..."

# Create HTTP Target Group
aws elbv2 create-target-group \
  --name envoy-gateway-http-test \
  --protocol TCP \
  --port 32080 \
  --vpc-id ${VPC_ID} \
  --target-type ip \
  --ip-address-type dualstack \
  --health-check-enabled \
  --health-check-protocol HTTP \
  --health-check-path /ready \
  --health-check-port 19001 \
  --health-check-interval-seconds 30 \
  --healthy-threshold-count 2 \
  --unhealthy-threshold-count 3

HTTP_TG_ARN="arn:aws:elasticloadbalancing:..."
```

**Option B: Terraform**

```hcl
# terraform/envoy-target-groups.tf
resource "aws_lb_target_group" "envoy_gateway_https" {
  name        = "envoy-gateway-https-test"
  port        = 32443
  protocol    = "TCP"
  vpc_id      = var.vpc_id
  target_type = "ip"
  ip_address_type = "dualstack"
  
  health_check {
    enabled             = true
    protocol            = "HTTP"
    path                = "/ready"
    port                = "19001"
    interval            = 30
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
  
  tags = {
    Name        = "envoy-gateway-https-test"
    Environment = "test"
    ManagedBy   = "terraform"
  }
}

resource "aws_lb_target_group" "envoy_gateway_http" {
  name        = "envoy-gateway-http-test"
  port        = 32080
  protocol    = "TCP"
  vpc_id      = var.vpc_id
  target_type = "ip"
  ip_address_type = "dualstack"
  
  health_check {
    enabled             = true
    protocol            = "HTTP"
    path                = "/ready"
    port                = "19001"
    interval            = 30
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
  
  tags = {
    Name        = "envoy-gateway-http-test"
    Environment = "test"
    ManagedBy   = "terraform"
  }
}

output "envoy_https_tg_arn" {
  value = aws_lb_target_group.envoy_gateway_https.arn
}

output "envoy_http_tg_arn" {
  value = aws_lb_target_group.envoy_gateway_http.arn
}
```

### Step 2: Create or Update NLB

**Option A: Create New NLB for Testing**

```bash
# Create new NLB for Envoy Gateway testing
aws elbv2 create-load-balancer \
  --name envoy-gateway-nlb-test \
  --type network \
  --scheme internet-facing \
  --ip-address-type dualstack \
  --subnets subnet-xxxxx subnet-yyyyy subnet-zzzzz \
  --tags Key=Name,Value=envoy-gateway-test Key=Environment,Value=test

# Get NLB ARN
NLB_ARN=$(aws elbv2 describe-load-balancers \
  --names envoy-gateway-nlb-test \
  --query 'LoadBalancers[0].LoadBalancerArn' \
  --output text)

# Create listeners
aws elbv2 create-listener \
  --load-balancer-arn ${NLB_ARN} \
  --protocol TCP \
  --port 443 \
  --default-actions Type=forward,TargetGroupArn=${HTTPS_TG_ARN}

aws elbv2 create-listener \
  --load-balancer-arn ${NLB_ARN} \
  --protocol TCP \
  --port 80 \
  --default-actions Type=forward,TargetGroupArn=${HTTP_TG_ARN}
```

**Option B: Add to Existing NLB with Weighted Routing**

```bash
# Modify existing listener to split traffic
# Get existing NGINX TG ARN
NGINX_TG_ARN="arn:aws:elasticloadbalancing:..."

# Update listener with weighted forwarding
aws elbv2 modify-listener \
  --listener-arn arn:aws:elasticloadbalancing:... \
  --default-actions \
    Type=forward,ForwardConfig='{
      "TargetGroups":[
        {"TargetGroupArn":"'${NGINX_TG_ARN}'","Weight":90},
        {"TargetGroupArn":"'${HTTPS_TG_ARN}'","Weight":10}
      ],
      "TargetGroupStickinessConfig":{"Enabled":false}
    }'
```

### Step 3: Create TargetGroupBinding Resources

```bash
# Update the manifest with your actual ARNs and security group IDs
# Edit: manifests/targetgroupbinding-envoy.yaml

# Replace placeholders:
# - YOUR_ACCOUNT_ID: Your AWS account ID
# - XXXXX, YYYYY: Target Group IDs
# - sg-xxxxx: Your NLB security group ID

# Apply TargetGroupBindings
kubectl apply -f manifests/targetgroupbinding-envoy.yaml
```

### Step 4: Verify TargetGroupBinding

```bash
# Check TargetGroupBindings
kubectl get targetgroupbindings -n envoy-gateway-system

# Should show:
# NAME                      SERVICE-NAME         SERVICE-PORT   TARGET-TYPE   AGE
# envoy-gateway-https-tgb   envoy-envoy-gateway  443            ip            1m
# envoy-gateway-http-tgb    envoy-envoy-gateway  80             ip            1m

# Check status
kubectl describe targetgroupbinding envoy-gateway-https-tgb -n envoy-gateway-system

# Verify targets are registered in AWS
aws elbv2 describe-target-health \
  --target-group-arn ${HTTPS_TG_ARN}

# Should show Envoy pod IPs as healthy targets
```

---

## Testing & Validation

### Step 1: Deploy HTTPRoute Resources

```bash
# Deploy all routes
kubectl apply -f helm/envoy-gateway/templates/httproute-dashboard.yaml
kubectl apply -f helm/envoy-gateway/templates/httproute-merchantfraud.yaml

# Verify routes
kubectl get httproute -A

# Check route status
kubectl describe httproute dashboard-envoy -n dashboard
kubectl describe httproute merchantfraud-envoy -n featurespace-micro
```

### Step 2: Configure DNS for Testing

```bash
# Get NLB hostname
NLB_HOSTNAME=$(aws elbv2 describe-load-balancers \
  --names envoy-gateway-nlb-test \
  --query 'LoadBalancers[0].DNSName' \
  --output text)

echo "NLB Hostname: ${NLB_HOSTNAME}"

# Create DNS records (Route53 example)
# dashboard-envoy-test.finfis.com → ${NLB_HOSTNAME}
# merchantfraud-envoy-test.finfis.com → ${NLB_HOSTNAME}
```

### Step 3: Test Endpoints

```bash
# Test Dashboard
curl -k https://dashboard-envoy-test.finfis.com/dashboard/

# Test redirect
curl -k -I https://dashboard-envoy-test.finfis.com/dashboard
# Should return 301

# Test Merchant Fraud API
curl -k https://merchantfraud-envoy-test.finfis.com/api/boarding/health

# Test CORS
curl -k -X OPTIONS -I \
  -H "Origin: https://merchantfraud-fesp-uk.finfis.com" \
  -H "Access-Control-Request-Method: POST" \
  -H "Access-Control-Request-Headers: Authorization, Content-Type" \
  https://merchantfraud-envoy-test.finfis.com/api/boarding
```

### Step 4: Run Comparison Tests

```bash
# Run full comparison suite
./scripts/compare-nginx-envoy.sh full

# Or run specific tests
./scripts/compare-nginx-envoy.sh cors \
  merchantfraud-fesp-uk.finfis.com \
  merchantfraud-envoy-test.finfis.com \
  /api/boarding \
  https://merchantfraud-fesp-uk.finfis.com

./scripts/compare-nginx-envoy.sh headers \
  merchantfraud-fesp-uk.finfis.com \
  merchantfraud-envoy-test.finfis.com \
  /api/boarding/health

./scripts/compare-nginx-envoy.sh performance \
  dashboard.finfis.com \
  dashboard-envoy-test.finfis.com \
  /dashboard/ \
  20
```

### Step 5: Verify OpenTelemetry Traces

```bash
# Check Envoy proxy logs for OTEL
kubectl logs -n envoy-gateway-system \
  -l gateway.envoyproxy.io/owning-gateway-name=envoy-gateway \
  | grep -i otel

# Check Grafana Cloud agent
kubectl logs -n monitoring -l app=grafana-cloud-grafana-agent | grep envoy

# Verify traces in Grafana Cloud
# - Service name: envoy-envoy-gateway
# - Look for spans with http.method, http.path, etc.
```

---

## ArgoCD Integration

### Step 1: Commit to Git

```bash
# Add all files
git add helm/envoy-gateway/ manifests/ argocd/ scripts/ docs/

# Commit
git commit -m "Add Envoy Gateway configuration for testing"

# Push
git push origin main
```

### Step 2: Deploy via ArgoCD

```bash
# Update ArgoCD application with your Git repo URL
# Edit: argocd/envoy-gateway-controller.yaml
# Replace: https://github.com/your-org/gateWayAPI.git

# Apply ArgoCD applications
kubectl apply -f argocd/envoy-gateway-controller.yaml
kubectl apply -f argocd/envoy-gateway-routes.yaml

# Wait for sync
argocd app sync envoy-gateway-controller
argocd app sync dashboard-envoy-route
argocd app sync merchantfraud-envoy-routes

# Check status
argocd app get envoy-gateway-controller
kubectl get gateway,httproute -A
```

---

## Production Migration

### Decision Point

After testing (2-4 weeks), decide:

**Option A: Stay with NGINX Ingress**
- Current setup meets all needs
- No migration needed

**Option B: Migrate to NGINX Gateway Fabric**
- Easier migration path
- Familiar technology
- Use existing NGINX Gateway Fabric Helm chart

**Option C: Migrate to Envoy Gateway**
- Testing validated all features work
- Want advanced traffic management
- Team comfortable with Envoy

### If Choosing Envoy Gateway

```bash
# 1. Update to production values
helm upgrade envoy-gateway ./helm/envoy-gateway \
  --namespace envoy-gateway-system \
  --values ./helm/envoy-gateway/values.yaml \
  --values ./helm/envoy-gateway/values-prod.yaml \
  --set global.environment=prod

# 2. Create production Target Groups and NLB

# 3. Update HTTPRoutes to use production hostnames
# Edit values-prod.yaml:
#   applications.dashboard.hostname: dashboard.finfis.com
#   applications.merchantfraud.hostname: merchantfraud-fesp-uk.finfis.com

# 4. Deploy updated routes
helm upgrade envoy-gateway ./helm/envoy-gateway \
  --namespace envoy-gateway-system \
  --values ./helm/envoy-gateway/values-prod.yaml

# 5. Update DNS (gradual with weighted routing)
# See NLB weighted routing setup above

# 6. Monitor for 1-2 weeks

# 7. Decommission NGINX Ingress
kubectl scale deployment ingress-nginx-controller -n ingress-nginx --replicas=0
# Wait 1 week
kubectl delete deployment ingress-nginx-controller -n ingress-nginx
```

---

## Troubleshooting

### Gateway Not Programmed

**Symptoms:**
```bash
kubectl get gateway envoy-gateway -n envoy-gateway-system
# Status: Programmed=False
```

**Solutions:**
```bash
# Check controller logs
kubectl logs -n envoy-gateway-system -l app.kubernetes.io/name=envoy-gateway

# Common issues:
# 1. TLS certificate not found
kubectl get secret wildcard-tls-cert -n default

# 2. GatewayClass not found
kubectl get gatewayclass envoy-gateway

# 3. Invalid configuration
kubectl describe gateway envoy-gateway -n envoy-gateway-system
```

### HTTPRoute Not Accepted

**Symptoms:**
```bash
kubectl get httproute -A
# Status: Accepted=False
```

**Solutions:**
```bash
# Check route status
kubectl describe httproute dashboard-envoy -n dashboard

# Common issues:
# 1. ParentRef doesn't match Gateway name/namespace
# 2. Backend service doesn't exist
kubectl get svc -n dashboard

# 3. Hostname conflicts
```

### TargetGroupBinding Failures

**Symptoms:**
```bash
kubectl describe targetgroupbinding envoy-gateway-https-tgb -n envoy-gateway-system
# Events: Failed to register targets
```

**Solutions:**
```bash
# 1. Check service exists
kubectl get svc envoy-envoy-gateway -n envoy-gateway-system

# 2. Verify security group allows traffic
aws ec2 describe-security-group-rules --filters "Name=group-id,Values=sg-xxxxx"

# 3. Check pod IPs are reachable
kubectl get pods -n envoy-gateway-system -o wide

# 4. Verify Target Group settings
aws elbv2 describe-target-groups --target-group-arns ${HTTPS_TG_ARN}
```

### Large Header Issues

**Symptoms:**
```bash
curl -H "X-Large-Header: ..." https://...
# Returns: 431 Request Header Fields Too Large
```

**Solutions:**
```bash
# Check EnvoyProxy bootstrap configuration
kubectl get envoyproxy envoy-proxy-config -n envoy-gateway-system -o yaml

# Verify buffer settings are applied:
# - per_connection_buffer_limit_bytes: 131072
# - max_request_headers_kb: 128

# Update if needed
kubectl edit envoyproxy envoy-proxy-config -n envoy-gateway-system
```

### CORS Not Working

**Symptoms:**
```bash
curl -X OPTIONS ...
# Missing Access-Control-* headers
```

**Solutions:**
```bash
# Check SecurityPolicy
kubectl get securitypolicy -n featurespace-micro

# Verify CORS configuration
kubectl describe securitypolicy merchantfraud-boarding-service-cors-policy -n featurespace-micro

# Test with ResponseHeaderModifier instead of SecurityPolicy
# (both approaches work, pick one)
```

### Performance Issues

**Symptoms:**
- High latency
- Timeouts

**Solutions:**
```bash
# Check resource usage
kubectl top pods -n envoy-gateway-system

# Scale up if needed
kubectl scale deployment envoy-gateway -n envoy-gateway-system --replicas=3

# Check Envoy proxy resources
kubectl get envoyproxy envoy-proxy-config -n envoy-gateway-system -o yaml | grep -A 10 resources

# Increase if needed
```

---

## Key Files Reference

| File | Purpose |
|------|---------|
| `helm/envoy-gateway/Chart.yaml` | Helm chart metadata |
| `helm/envoy-gateway/values.yaml` | Default configuration |
| `helm/envoy-gateway/values-test.yaml` | Test environment overrides |
| `helm/envoy-gateway/values-prod.yaml` | Production overrides |
| `helm/envoy-gateway/templates/gateway.yaml` | Gateway resource |
| `helm/envoy-gateway/templates/httproute-*.yaml` | HTTPRoute resources |
| `helm/envoy-gateway/templates/envoy-proxy-config.yaml` | EnvoyProxy configuration |
| `manifests/targetgroupbinding-envoy.yaml` | TargetGroupBinding resources |
| `argocd/envoy-gateway-controller.yaml` | ArgoCD application for controller |
| `argocd/envoy-gateway-routes.yaml` | ArgoCD applications for routes |
| `scripts/install-envoy-gateway.sh` | Installation automation |
| `scripts/compare-nginx-envoy.sh` | Comparison testing |

---

## Next Steps

1. ✅ Complete prerequisites
2. ✅ Install Envoy Gateway
3. ✅ Create Target Groups and TargetGroupBindings
4. ✅ Deploy HTTPRoutes
5. ✅ Test all endpoints
6. ✅ Run comparison tests
7. ⏳ Monitor for 2-4 weeks
8. ⏳ Make production decision
9. ⏳ Migrate or stay with current setup

## Support

- **Documentation**: `docs/` directory
- **Troubleshooting**: This guide, section above
- **Comparison**: `docs/nginx-vs-envoy-comparison.md`
- **Scripts**: `scripts/` directory
