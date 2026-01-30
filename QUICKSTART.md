# Quick Start Guide - Using Official NGINX Gateway Fabric Chart

Fast deployment guide for new IPv6 cluster with official Helm chart.

## Prerequisites

- ✅ New AWS EKS IPv6 cluster
- ✅ kubectl configured
- ✅ Helm 3.x installed
- ✅ Gateway API CRDs installed

## Two Deployment Methods

### Method 1: Direct Helm (Fast) ⚡

```bash
# 1. Install Gateway API CRDs
kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.2.0/standard-install.yaml

# 2. Install NGINX Gateway Fabric using official chart
helm install nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --version 1.5.0 \
  --namespace nginx-gateway \
  --create-namespace \
  --values helm/nginx-gateway-fabric-values/values-prod.yaml \
  --wait

# 3. Deploy your application routes
helm install application-routes ./helm/application-routes \
  --namespace default \
  --values helm/application-routes/values.yaml

# 4. Verify
kubectl get gateway,httproute -A
kubectl get pods -n nginx-gateway

# Done! ✅
```

### Method 2: ArgoCD (GitOps - Recommended) 🚀

```bash
# 1. Commit your code to Git
git add .
git commit -m "Add NGINX Gateway Fabric configuration"
git push origin main

# 2. Install Gateway API CRDs (one time)
kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.2.0/standard-install.yaml

# 3. Update ArgoCD apps with your Git repo URL
# Edit: argocd/nginx-gateway-fabric-official.yaml
# Edit: argocd/application-routes.yaml
# Replace: https://github.com/your-org/gateWayAPI.git

# 4. Deploy via ArgoCD
kubectl apply -f argocd/nginx-gateway-fabric-official.yaml
kubectl apply -f argocd/application-routes.yaml

# 5. Wait for sync (or trigger manually)
argocd app sync nginx-gateway-fabric
argocd app sync application-routes

# 6. Verify
kubectl get gateway,httproute -A
argocd app get nginx-gateway-fabric

# Done! ✅
```

## Upgrade NGINX Gateway Fabric

### With Helm
```bash
# Check available versions
helm search repo nginx-gateway-fabric --versions

# Upgrade to new version
helm upgrade nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --version 1.6.0 \
  --namespace nginx-gateway \
  --reuse-values

# Or update your customizations
helm upgrade nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --namespace nginx-gateway \
  --values helm/nginx-gateway-fabric-values/values-prod.yaml
```

### With ArgoCD
```bash
# Update version in ArgoCD app
kubectl patch application nginx-gateway-fabric -n argocd \
  --type merge \
  -p '{"spec":{"source":{"targetRevision":"1.6.0"}}}'

# ArgoCD auto-syncs the upgrade
```

## File Structure

```
gateWayAPI/
│
├── helm/
│   ├── nginx-gateway-fabric-values/    # Your customizations
│   │   ├── values-prod.yaml            # ← Edit this for production
│   │   └── values-test.yaml            # ← Edit this for test
│   │
│   └── application-routes/             # Your Gateway/HTTPRoutes
│       ├── Chart.yaml
│       ├── values.yaml                 # ← Edit this for your apps
│       └── templates/
│           ├── gateway.yaml
│           ├── httproute-dashboard.yaml
│           └── httproute-merchantfraud.yaml
│
└── argocd/                              # ArgoCD applications
    ├── nginx-gateway-fabric-official.yaml
    └── application-routes.yaml
```

## What Gets Deployed

**NGINX Gateway Fabric (Official Chart):**
- ✅ Controller deployment
- ✅ NGINX proxy pods
- ✅ GatewayClass resource
- ✅ ServiceMonitor (metrics)
- ✅ All RBAC and security

**Application Routes (Your Chart):**
- ✅ Gateway resource
- ✅ HTTPRoute for Dashboard
- ✅ HTTPRoute for Merchant Fraud
- ✅ BackendTLSPolicy for HTTPS backends

## Verify Deployment

```bash
# Check NGINX Gateway Fabric
kubectl get pods -n nginx-gateway
kubectl get gatewayclass

# Check your Gateway
kubectl get gateway nginx-gateway -n nginx-gateway
kubectl describe gateway nginx-gateway -n nginx-gateway

# Check HTTPRoutes
kubectl get httproute -A
kubectl describe httproute dashboard -n dashboard

# Check service (for TargetGroupBinding)
kubectl get svc -n nginx-gateway
```

## Next Steps

1. **Create TargetGroupBinding** (see `manifests/` directory)
2. **Configure NLB** with weighted routing
3. **Update DNS** to point to NLB
4. **Test endpoints**
5. **Shift traffic** gradually (0% → 10% → 50% → 100%)

## Customization

### Update Your Settings

Edit `helm/nginx-gateway-fabric-values/values-prod.yaml`:

```yaml
nginx-gateway:
  replicaCount: 3  # Adjust replica count
  service:
    ports:
      http: 31080   # Your NodePort
      https: 31443  # Your NodePort

nginx:
  config:
    entries:
      http-snippets: |
        # Your custom NGINX config
        client_header_buffer_size 4k;
        large_client_header_buffers 8 128k;

telemetry:
  exporter:
    endpoint: your-otel-collector:4317
```

Then upgrade:
```bash
helm upgrade nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --namespace nginx-gateway \
  --values helm/nginx-gateway-fabric-values/values-prod.yaml
```

### Update Your Applications

Edit `helm/application-routes/values.yaml`:

```yaml
dashboard:
  hostname: dashboard.finfis.com
  service:
    name: your-dashboard-service
    port: 443

merchantfraud:
  hostname: merchantfraud-fesp-uk.finfis.com
  services:
    - name: your-service
      port: 8080
      path: /api/path
```

Then upgrade:
```bash
helm upgrade application-routes ./helm/application-routes \
  --namespace default \
  --values helm/application-routes/values.yaml
```

## Benefits

✅ **Official Chart** - Easy upgrades, official support  
✅ **Separated Concerns** - Infrastructure vs Applications  
✅ **GitOps Ready** - Managed by ArgoCD  
✅ **Version Controlled** - All customizations in Git  
✅ **Production Ready** - Battle-tested configuration  

## Troubleshooting

### Chart not found
```bash
# Make sure you're using OCI registry
helm pull oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric --version 1.5.0

# Or add traditional repo (if available)
helm repo add nginx-gateway https://nginx.github.io/nginx-gateway-fabric
helm repo update
```

### Values not applied
```bash
# Check what values are used
helm get values nginx-gateway-fabric -n nginx-gateway

# Test template rendering
helm template nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --values helm/nginx-gateway-fabric-values/values-prod.yaml
```

### Gateway not ready
```bash
# Check controller logs
kubectl logs -n nginx-gateway -l app.kubernetes.io/name=nginx-gateway

# Check Gateway status
kubectl describe gateway nginx-gateway -n nginx-gateway
```

## Full Documentation

- **Detailed Setup:** [docs/deployment-with-official-chart.md](docs/deployment-with-official-chart.md)
- **Comparison Guide:** [docs/nginx-vs-envoy-comparison.md](docs/nginx-vs-envoy-comparison.md)
- **Migration Plan:** [MIGRATION_PLAN.md](MIGRATION_PLAN.md)

---

**You're ready to deploy! Start with Method 1 (Helm) for quick testing, then move to Method 2 (ArgoCD) for production.** 🚀
