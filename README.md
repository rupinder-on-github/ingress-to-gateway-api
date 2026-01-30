# Gateway API Migration Project

Complete Gateway API implementation for AWS EKS IPv6 cluster with comprehensive support for both NGINX Gateway Fabric and Envoy Gateway.

## 📋 Overview

This repository contains everything needed to migrate from NGINX Ingress Controller to Gateway API, with Helm charts, ArgoCD configurations, and comprehensive documentation for both implementations.

### Current State
- ✅ NGINX Ingress Controller with NodePort service
- ✅ AWS EKS IPv6 dual-stack cluster
- ✅ Network Load Balancer with TargetGroupBinding (IP mode)
- ✅ OpenTelemetry → Grafana Cloud
- ✅ Managed by ArgoCD

### Target State Options
1. **NGINX Gateway Fabric** (Recommended for your use case)
2. **Envoy Gateway** (Alternative for advanced features)

## 🚀 Quick Start

### Option 1: NGINX Gateway Fabric (Recommended) - Using Official Chart

```bash
# Install Gateway API CRDs
kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.2.0/standard-install.yaml

# Install NGINX Gateway Fabric (official chart)
helm install nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --version 1.5.0 \
  --namespace nginx-gateway \
  --create-namespace \
  --values helm/nginx-gateway-fabric-values/values-prod.yaml

# Deploy your application routes
helm install application-routes ./helm/application-routes \
  --namespace default

# Verify
kubectl get gateway,httproute -A
```

**See [QUICKSTART.md](QUICKSTART.md) for detailed steps!**

### Option 2: Envoy Gateway (For Testing)

```bash
# Install Envoy Gateway
ENVIRONMENT=test ./scripts/install-envoy-gateway.sh

# Deploy Gateway and HTTPRoutes
helm upgrade --install envoy-gateway ./helm/envoy-gateway \
  --namespace envoy-gateway-system \
  --values ./helm/envoy-gateway/values.yaml \
  --values ./helm/envoy-gateway/values-test.yaml

# Verify
kubectl get gateway,httproute -A
```

## 📁 Repository Structure

```
gateWayAPI/
├── README.md                                 # This file
├── QUICKSTART.md                             # Fast deployment guide ⚡
├── MIGRATION_PLAN.md                         # Overall migration strategy
│
├── helm/
│   ├── nginx-gateway-fabric-values/          # Your customizations for official chart
│   │   ├── values-prod.yaml                  # Production overrides
│   │   └── values-test.yaml                  # Test environment
│   │
│   ├── application-routes/                   # Your Gateway/HTTPRoute resources
│   │   ├── Chart.yaml
│   │   ├── values.yaml                       # Your apps config
│   │   └── templates/
│   │       ├── gateway.yaml                  # Gateway resource
│   │       ├── httproute-dashboard.yaml      # Dashboard routes
│   │       └── httproute-merchantfraud.yaml  # Merchant Fraud routes
│   │
│   ├── nginx-gateway-fabric/                 # [Legacy] Custom chart (if needed)
│   │   └── ...
│   │
│   └── envoy-gateway/                        # [Alternative] Envoy Gateway chart
│       └── ...
│
├── manifests/
│   ├── targetgroupbinding-envoy.yaml         # Envoy TGB resources
│   └── (NGINX TGB resources in Helm chart)
│
├── argocd/
│   ├── nginx-gateway-fabric-official.yaml    # Official chart via ArgoCD ⭐
│   ├── application-routes.yaml               # Your routes via ArgoCD ⭐
│   ├── gateway-api-controller.yaml           # [Legacy] Custom chart
│   ├── gateway-resources.yaml                # [Legacy] Gateway resources
│   ├── envoy-gateway-controller.yaml         # [Alternative] Envoy Gateway
│   └── envoy-gateway-routes.yaml             # [Alternative] Envoy routes
│
├── scripts/
│   ├── install-gateway-api.sh                # Install NGINX Gateway Fabric
│   ├── install-envoy-gateway.sh              # Install Envoy Gateway
│   ├── migrate-ingress-to-httproute.sh       # Migration helper
│   ├── validate-migration.sh                 # Validation tests
│   ├── compare-nginx-envoy.sh                # Compare implementations
│   └── rollback.sh                           # Rollback script
│
└── docs/
    ├── annotation-mapping.md                 # NGINX Ingress → Gateway API
    ├── deployment-guide.md                   # NGINX Gateway Fabric guide
    ├── envoy-gateway-complete-setup.md       # Envoy Gateway guide
    ├── nginx-vs-envoy-comparison.md          # Complete comparison
    └── troubleshooting.md                    # Common issues
```

## 📖 Documentation

### Getting Started
- **[Quick Start Guide](QUICKSTART.md)** ⚡ - Fast deployment with official chart
- **[Migration Plan](MIGRATION_PLAN.md)** - Overall strategy and phases
- **[Annotation Mapping](docs/annotation-mapping.md)** - NGINX Ingress → Gateway API
- **[Comparison Guide](docs/nginx-vs-envoy-comparison.md)** - NGINX vs Envoy decision guide

### Implementation Guides
- **[Official Chart Deployment](docs/deployment-with-official-chart.md)** ⭐ - Using official NGINX chart (recommended)
- **[NGINX Gateway Fabric Setup](docs/deployment-guide.md)** - Complete deployment guide (custom chart)
- **[Envoy Gateway Setup](docs/envoy-gateway-complete-setup.md)** - Complete deployment guide

### Reference
- **[Troubleshooting](docs/troubleshooting.md)** - Common issues and solutions

## 🎯 Use Cases Covered

### Your Specific Requirements

All configurations support:

1. **✅ Large Headers (128KB)** - User entitlement data
   - NGINX: ClientSettingsPolicy
   - Envoy: EnvoyProxy bootstrap config

2. **✅ CORS Configuration** - Merchant Fraud services
   - NGINX: ResponseHeaderModifier
   - Envoy: SecurityPolicy + ResponseHeaderModifier

3. **✅ Path Rewriting** - Dashboard /dashboard → /
   - Both: URLRewrite filter (identical)

4. **✅ SSL/TLS Backend** - Dashboard HTTPS backend
   - Both: BackendTLSPolicy (identical)

5. **✅ OpenTelemetry** - Traces to Grafana Cloud
   - NGINX: NginxGateway observability config
   - Envoy: EnvoyProxy telemetry config

6. **✅ NodePort + TargetGroupBinding** - IP mode
   - Both: Identical service configuration

7. **✅ IPv6 Dual-Stack** - AWS EKS
   - Both: Full support with PreferDualStack

## 🔧 Configuration Examples

### NGINX Gateway Fabric

```yaml
# Simple, familiar NGINX configuration
apiVersion: gateway.nginx.org/v1alpha1
kind: NginxGateway
metadata:
  name: nginx-gateway-config
spec:
  observability:
    tracing:
      strategy: otlp
      ratio: 100
```

### Envoy Gateway

```yaml
# Powerful Envoy configuration
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: EnvoyProxy
metadata:
  name: envoy-proxy-config
spec:
  telemetry:
    tracing:
      provider:
        type: OpenTelemetry
        host: grafana-cloud-grafana-agent.monitoring.svc.cluster.local
        port: 4317
      samplingRate: 100
```

### HTTPRoute (Portable!)

```yaml
# Works with BOTH NGINX and Envoy!
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: my-route
spec:
  parentRefs:
  - name: my-gateway
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /api
    filters:
    - type: URLRewrite
      urlRewrite:
        path:
          type: ReplacePrefixMatch
          replacePrefixMatch: /
    backendRefs:
    - name: my-service
      port: 8080
```

## 🚦 Migration Paths

### Path 1: NGINX Ingress → NGINX Gateway Fabric (Recommended)

```
Week 1-2: Install and configure
Week 2-3: Testing and validation
Week 3-4: Gradual traffic migration (10% → 50% → 100%)
Week 4-5: Complete cutover

Total: 4-5 weeks
Effort: Low
Risk: Low
```

### Path 2: NGINX Ingress → Envoy Gateway

```
Week 1-2: Install and learn Envoy concepts
Week 2-4: Convert all configurations
Week 4-6: Testing and validation
Week 6-8: Gradual traffic migration
Week 8-11: Complete cutover and optimization

Total: 7-11 weeks
Effort: Medium
Risk: Medium
```

### Path 3: NGINX Gateway Fabric → Envoy Gateway

```
Week 1: Deploy Envoy alongside NGINX Gateway Fabric
Week 2: Update policies (HTTPRoutes work as-is!)

Total: 1-2 weeks
Effort: Low (thanks to Gateway API portability!)
Risk: Low
```

## 📊 Decision Matrix

| Factor | NGINX Gateway Fabric | Envoy Gateway |
|--------|---------------------|---------------|
| **Migration Time** | 4-5 weeks ⭐⭐⭐⭐⭐ | 7-11 weeks ⭐⭐⭐ |
| **Learning Curve** | Minimal ⭐⭐⭐⭐⭐ | 2-3 weeks ⭐⭐⭐ |
| **Feature Set** | Good ⭐⭐⭐⭐ | Excellent ⭐⭐⭐⭐⭐ |
| **Performance** | Excellent ⭐⭐⭐⭐⭐ | Very Good ⭐⭐⭐⭐ |
| **Troubleshooting** | Easy ⭐⭐⭐⭐⭐ | Moderate ⭐⭐⭐ |
| **Resource Usage** | Lower ⭐⭐⭐⭐⭐ | Higher ⭐⭐⭐ |
| **Service Mesh** | Separate ⭐⭐⭐ | Integrated ⭐⭐⭐⭐⭐ |

**For Your Use Case: NGINX Gateway Fabric** 🏆

## 🧪 Testing Both Implementations

Want to test both? Here's how:

```bash
# 1. Install NGINX Gateway Fabric
./scripts/install-gateway-api.sh

# 2. Install Envoy Gateway (parallel)
ENVIRONMENT=test ./scripts/install-envoy-gateway.sh

# 3. Deploy routes to both
helm install nginx-routes ./helm/nginx-gateway-fabric
helm install envoy-routes ./helm/envoy-gateway

# 4. Compare
./scripts/compare-nginx-envoy.sh full

# 5. Make informed decision!
```

## 🔐 Security & Best Practices

### Production Checklist

- [x] Gateway API CRDs installed
- [x] TLS certificates configured
- [x] NetworkPolicies enabled
- [x] RBAC configured
- [x] Resource limits set
- [x] Pod disruption budgets configured
- [x] Monitoring and alerting set up
- [x] Backup and rollback plan ready

### Helm Values

All sensitive values are parameterized:

```yaml
# values-prod.yaml
global:
  clusterName: your-cluster
  region: us-east-1
  environment: prod
  domain: finfis.com

# Reference via:
{{- .Values.global.domain }}
```

## 📈 Monitoring

### Metrics

Both implementations expose Prometheus metrics:

```yaml
# ServiceMonitor for Prometheus
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: gateway-metrics
spec:
  selector:
    matchLabels:
      app: gateway
  endpoints:
  - port: metrics
    interval: 30s
```

### Dashboards

Grafana dashboards included for:
- Request rate and latency
- Error rates (4xx, 5xx)
- Backend health
- Resource utilization
- OpenTelemetry traces

## 🤝 Contributing

### Making Changes

1. Update Helm values in `values.yaml`
2. Test locally: `helm template ./helm/nginx-gateway-fabric`
3. Deploy to test environment
4. Validate with `./scripts/validate-migration.sh`
5. Commit and push (ArgoCD auto-syncs)

### Adding New Routes

1. Add service definition to `values.yaml`
2. Helm will generate HTTPRoute automatically
3. Or create custom HTTPRoute in `templates/`

## 🆘 Support

### Troubleshooting

```bash
# Check Gateway status
kubectl describe gateway nginx-gateway -n default

# Check HTTPRoute status
kubectl describe httproute my-route -n my-namespace

# View logs
kubectl logs -n nginx-gateway -l app.kubernetes.io/name=nginx-gateway-fabric -f

# Run validation
./scripts/validate-migration.sh health
```

### Common Issues

See **[Troubleshooting Guide](docs/troubleshooting.md)** for:
- Gateway not programmed
- HTTPRoute not accepted
- TargetGroupBinding failures
- CORS issues
- Large header problems

## 📝 Next Steps

1. **Review** [Migration Plan](MIGRATION_PLAN.md)
2. **Compare** [NGINX vs Envoy](docs/nginx-vs-envoy-comparison.md)
3. **Choose** implementation (NGINX Gateway Fabric recommended)
4. **Install** using scripts or Helm
5. **Test** thoroughly
6. **Deploy** to production
7. **Monitor** and optimize

## 📜 License

Internal use - Platform Team

## 👥 Maintainers

- Platform Team
- Email: platform@finfis.com

---

## Quick Commands Reference

```bash
# Install NGINX Gateway Fabric (Official Chart - Recommended)
helm install nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --version 1.5.0 \
  --namespace nginx-gateway \
  --create-namespace \
  --values helm/nginx-gateway-fabric-values/values-prod.yaml

# Deploy application routes
helm install application-routes ./helm/application-routes

# Upgrade NGINX Gateway Fabric (easy!)
helm upgrade nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --version 1.6.0 \
  --namespace nginx-gateway \
  --reuse-values

# Install Envoy Gateway (alternative)
./scripts/install-envoy-gateway.sh

# Compare implementations
./scripts/compare-nginx-envoy.sh full

# Validate migration
./scripts/validate-migration.sh full

# Check status
kubectl get gateway,httproute,targetgroupbinding -A

# View logs
kubectl logs -n nginx-gateway -l app.kubernetes.io/name=nginx-gateway-fabric -f

# Rollback if needed
./scripts/rollback.sh

# Deploy via ArgoCD
kubectl apply -f argocd/gateway-api-controller.yaml
```

---

**Ready to migrate? Start with the [Migration Plan](MIGRATION_PLAN.md)!** 🚀
