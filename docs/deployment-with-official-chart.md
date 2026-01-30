# Deployment Guide Using Official NGINX Gateway Fabric Chart

Complete guide for deploying NGINX Gateway Fabric using the official Helm chart with custom values.

## Why Use Official Chart?

✅ **Easy upgrades** - Just update chart version  
✅ **Official support** - Maintained by NGINX Inc  
✅ **Bug fixes** - Automatic security patches  
✅ **Best practices** - Battle-tested configurations  
✅ **Community** - Large user base  

## Architecture

```
Official Chart (NGINX Gateway Fabric)
        ↓
  Your Values File
  (customizations)
        ↓
Custom Chart (Application Routes)
  - Gateway
  - HTTPRoutes
  - Policies
```

## Installation Methods

### Method 1: Direct Helm (Quick Start)

```bash
# Add Helm repository
helm repo add nginx-gateway https://github.com/nginxinc/nginx-gateway-fabric/releases
helm repo update

# Or use OCI registry (recommended)
# Install with your custom values
helm install nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --version 1.5.0 \
  --namespace nginx-gateway \
  --create-namespace \
  --values helm/nginx-gateway-fabric-values/values-prod.yaml \
  --wait

# Verify installation
kubectl get pods -n nginx-gateway
kubectl get gatewayclass
```

### Method 2: ArgoCD (GitOps - Recommended)

```bash
# 1. Commit your values files to Git
git add helm/nginx-gateway-fabric-values/
git commit -m "Add NGINX Gateway Fabric custom values"
git push

# 2. Apply ArgoCD applications
kubectl apply -f argocd/nginx-gateway-fabric-official.yaml
kubectl apply -f argocd/application-routes.yaml

# 3. Sync (or wait for auto-sync)
argocd app sync nginx-gateway-fabric
argocd app sync application-routes

# 4. Verify
kubectl get gateway,httproute -A
```

## Upgrading NGINX Gateway Fabric

### Upgrade with Helm

```bash
# Update to new version
helm upgrade nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --version 1.6.0 \
  --namespace nginx-gateway \
  --values helm/nginx-gateway-fabric-values/values-prod.yaml \
  --wait

# Or just update your values
helm upgrade nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --namespace nginx-gateway \
  --reuse-values \
  --values helm/nginx-gateway-fabric-values/values-prod.yaml
```

### Upgrade with ArgoCD

```bash
# Update targetRevision in ArgoCD application
kubectl patch application nginx-gateway-fabric -n argocd \
  --type merge \
  -p '{"spec":{"source":{"targetRevision":"1.6.0"}}}'

# ArgoCD will auto-sync the upgrade
argocd app sync nginx-gateway-fabric
```

## File Structure

```
gateWayAPI/
├── helm/
│   ├── nginx-gateway-fabric-values/
│   │   ├── values-prod.yaml         # Production customizations
│   │   └── values-test.yaml         # Test environment
│   │
│   └── application-routes/          # Your app routes
│       ├── Chart.yaml
│       ├── values.yaml
│       └── templates/
│           ├── gateway.yaml
│           ├── httproute-dashboard.yaml
│           └── httproute-merchantfraud.yaml
│
├── argocd/
│   ├── nginx-gateway-fabric-official.yaml  # Official chart via ArgoCD
│   └── application-routes.yaml             # Your routes via ArgoCD
│
└── docs/
    └── deployment-with-official-chart.md   # This file
```

## Customization Options

### values-prod.yaml Structure

```yaml
# Only specify what you need to customize
# Everything else uses chart defaults

nginx-gateway:
  replicaCount: 3
  service:
    type: NodePort
    ports:
      http: 31080
      https: 31443
  resources:
    limits:
      cpu: 1000m
      memory: 1Gi

nginx:
  config:
    entries:
      http-snippets: |
        client_header_buffer_size 4k;
        large_client_header_buffers 8 128k;

telemetry:
  exporter:
    endpoint: grafana-cloud-grafana-agent.monitoring.svc.cluster.local:4317
```

## Common Customizations

### 1. NodePort Configuration

```yaml
# helm/nginx-gateway-fabric-values/values-prod.yaml
nginx-gateway:
  service:
    type: NodePort
    ports:
      http: 31080
      https: 31443
    ipFamilyPolicy: PreferDualStack
    ipFamilies:
    - IPv6
    - IPv4
```

### 2. Large Headers

```yaml
nginx:
  config:
    entries:
      http-snippets: |
        client_header_buffer_size 4k;
        large_client_header_buffers 8 128k;
        client_max_body_size 50m;
```

### 3. OpenTelemetry

```yaml
telemetry:
  exporter:
    endpoint: grafana-cloud-grafana-agent.monitoring.svc.cluster.local:4317
  samplingRate: 10  # 10% in production
```

### 4. High Availability

```yaml
nginx-gateway:
  replicaCount: 3
  affinity:
    podAntiAffinity:
      preferredDuringSchedulingIgnoredDuringExecution:
      - weight: 100
        podAffinityTerm:
          labelSelector:
            matchLabels:
              app.kubernetes.io/name: nginx-gateway
          topologyKey: kubernetes.io/hostname

podDisruptionBudget:
  enabled: true
  minAvailable: 2
```

## Deploy Application Routes

After NGINX Gateway Fabric is installed:

```bash
# Deploy Gateway and HTTPRoutes
helm install application-routes ./helm/application-routes \
  --namespace default \
  --values helm/application-routes/values.yaml

# Or via ArgoCD (already configured)
argocd app sync application-routes

# Verify
kubectl get gateway nginx-gateway -n nginx-gateway
kubectl get httproute -A
```

## Upgrade Strategy

### For NGINX Gateway Fabric Updates

1. Check release notes
2. Update `targetRevision` in ArgoCD app or Helm chart version
3. Test in test environment first
4. Apply to production
5. Monitor

```bash
# Check available versions
helm search repo nginx-gateway-fabric --versions

# Test upgrade in test environment
helm upgrade nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --version 1.6.0 \
  --namespace nginx-gateway \
  --values helm/nginx-gateway-fabric-values/values-test.yaml \
  --dry-run

# Apply to production
helm upgrade nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --version 1.6.0 \
  --namespace nginx-gateway \
  --values helm/nginx-gateway-fabric-values/values-prod.yaml
```

### For Application Routes Updates

```bash
# Just update your Helm chart
helm upgrade application-routes ./helm/application-routes \
  --namespace default \
  --values helm/application-routes/values.yaml

# Or commit to Git and ArgoCD auto-syncs
git add helm/application-routes/
git commit -m "Update application routes"
git push
```

## Benefits of This Approach

### ✅ Easy Upgrades
```bash
# Single command to upgrade
helm upgrade nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --version 1.6.0 \
  --reuse-values
```

### ✅ Official Support
- NGINX Inc maintains the chart
- Security patches automatically available
- Community support

### ✅ Separation of Concerns
- Infrastructure (NGINX Gateway Fabric) separate from apps
- Update apps without touching infrastructure
- Update infrastructure without touching apps

### ✅ Version Control
- Your customizations in Git
- Official chart pulled from registry
- Easy rollback

## Rollback

```bash
# Helm rollback
helm rollback nginx-gateway-fabric -n nginx-gateway

# Or specify revision
helm rollback nginx-gateway-fabric 1 -n nginx-gateway

# Check history
helm history nginx-gateway-fabric -n nginx-gateway
```

## Monitoring Upgrades

```bash
# Watch pods during upgrade
kubectl get pods -n nginx-gateway -w

# Check Gateway status
kubectl get gateway nginx-gateway -n nginx-gateway

# Verify HTTPRoutes still work
kubectl get httproute -A

# Test endpoints
curl -k https://dashboard.finfis.com/dashboard/
```

## Troubleshooting

### Values Not Applied

```bash
# Check what values are being used
helm get values nginx-gateway-fabric -n nginx-gateway

# Verify values file syntax
helm template nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --values helm/nginx-gateway-fabric-values/values-prod.yaml
```

### Upgrade Fails

```bash
# Check what changed
helm diff upgrade nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --version 1.6.0 \
  --values helm/nginx-gateway-fabric-values/values-prod.yaml

# Rollback
helm rollback nginx-gateway-fabric -n nginx-gateway
```

## Best Practices

1. **Always test upgrades** in test environment first
2. **Use specific versions** in ArgoCD (not `latest`)
3. **Version your values files** in Git
4. **Monitor after upgrades** for at least 24 hours
5. **Keep rollback plan ready**
6. **Document customizations** in values file comments

## Next Steps

1. ✅ Deploy NGINX Gateway Fabric with official chart
2. ✅ Deploy your application routes
3. ✅ Create TargetGroupBindings
4. ✅ Test thoroughly
5. ✅ Set up ArgoCD for GitOps
6. ✅ Monitor and enjoy easy upgrades!

## Summary

**Official Chart Path:**
- NGINX Gateway Fabric: Official chart + your values
- Application Routes: Your custom chart
- Managed by: ArgoCD (GitOps)
- Upgrades: Simple version update
- Maintenance: Minimal effort

**Perfect for production! 🚀**
