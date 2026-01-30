# Why Use Official NGINX Gateway Fabric Chart?

Detailed explanation of benefits and comparison between custom chart vs official chart approach.

## TL;DR

✅ **Use Official Chart:** Easier upgrades, official support, less maintenance  
⚠️ **Custom Chart:** More work to maintain, harder to upgrade  

## Comparison

| Aspect | Official Chart | Custom Chart |
|--------|---------------|--------------|
| **Upgrades** | ⭐⭐⭐⭐⭐ Single command | ⭐⭐ Manual updates needed |
| **Maintenance** | ⭐⭐⭐⭐⭐ NGINX maintains | ⭐⭐ You maintain |
| **Security Patches** | ⭐⭐⭐⭐⭐ Automatic | ⭐⭐ Manual application |
| **Bug Fixes** | ⭐⭐⭐⭐⭐ Upstream fixes | ⭐⭐ You fix or wait |
| **Support** | ⭐⭐⭐⭐⭐ Official support | ⭐⭐ Community only |
| **Best Practices** | ⭐⭐⭐⭐⭐ Built-in | ⭐⭐⭐ You implement |
| **Customization** | ⭐⭐⭐⭐ Via values | ⭐⭐⭐⭐⭐ Full control |
| **Learning Curve** | ⭐⭐⭐⭐⭐ Standard Helm | ⭐⭐⭐ Custom templates |

## Upgrade Comparison

### Official Chart (Recommended) ✅

```bash
# Version 1.5.0 → 1.6.0 upgrade
helm upgrade nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --version 1.6.0 \
  --namespace nginx-gateway \
  --reuse-values

# Done in 30 seconds!
```

**Includes:**
- All bug fixes from 1.5.0 → 1.6.0
- Security patches
- Performance improvements
- New features
- Updated best practices

### Custom Chart ⚠️

```bash
# You need to:
# 1. Check release notes
# 2. Update templates manually
# 3. Test changes
# 4. Update CRD versions
# 5. Update RBAC rules
# 6. Update image tags
# 7. Update configurations
# 8. Test again
# 9. Apply to cluster

# Takes hours or days!
```

## Real-World Example: Security Patch

### Scenario: Critical Security Vulnerability

**With Official Chart:**
```bash
# NGINX releases patch: 1.5.1
# You run:
helm upgrade nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --version 1.5.1 \
  --namespace nginx-gateway \
  --reuse-values

# Patched in minutes!
```

**With Custom Chart:**
```bash
# 1. Wait for announcement
# 2. Review changes in official chart
# 3. Update your custom templates
# 4. Test thoroughly (can't just trust it)
# 5. Commit changes
# 6. Deploy

# Takes hours or days to patch!
```

## Architecture

### Official Chart Approach (Recommended)

```
┌─────────────────────────────────────────┐
│  Official NGINX Gateway Fabric Chart    │ ← Maintained by NGINX Inc
│  oci://ghcr.io/nginxinc/charts/...     │ ← Always up-to-date
└─────────────────┬───────────────────────┘
                  │
                  │ helm install/upgrade
                  ↓
┌─────────────────────────────────────────┐
│     Your Custom Values File              │ ← You maintain (simple)
│     values-prod.yaml                     │ ← Just your settings
│     - NodePort: 31080                    │
│     - Replicas: 3                        │
│     - Resources: ...                     │
└─────────────────┬───────────────────────┘
                  │
                  │ applied to
                  ↓
┌─────────────────────────────────────────┐
│     Deployed NGINX Gateway Fabric        │
└─────────────────────────────────────────┘
```

**You maintain:** ~100 lines of YAML (values file)  
**NGINX maintains:** ~2000+ lines of templates, logic, best practices

### Custom Chart Approach

```
┌─────────────────────────────────────────┐
│     Your Custom Chart                    │ ← You maintain everything
│     - All templates                      │ ← You update
│     - All logic                          │ ← You debug
│     - All RBAC                           │ ← You secure
│     - All configurations                 │ ← You optimize
└─────────────────┬───────────────────────┘
                  │
                  │ You keep in sync with upstream
                  ↓
┌─────────────────────────────────────────┐
│     Deployed NGINX Gateway Fabric        │
└─────────────────────────────────────────┘
```

**You maintain:** ~2000+ lines of YAML  
**Risk:** Drift from official best practices

## Customization Examples

### Official Chart - Custom Values

```yaml
# helm/nginx-gateway-fabric-values/values-prod.yaml
# Only 50-100 lines of customizations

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
        large_client_header_buffers 8 128k;

telemetry:
  exporter:
    endpoint: otel-collector:4317
```

**Pros:**
- ✅ Simple and focused
- ✅ Easy to understand
- ✅ Easy to review in PRs
- ✅ Compatible with future versions

### Custom Chart - Full Templates

```yaml
# You need to maintain ALL of this:
# - deployment.yaml (200+ lines)
# - service.yaml (100+ lines)
# - rbac.yaml (300+ lines)
# - configmap.yaml (150+ lines)
# - serviceaccount.yaml (50+ lines)
# - poddisruptionbudget.yaml (50+ lines)
# - hpa.yaml (100+ lines)
# - networkpolicy.yaml (100+ lines)
# - servicemonitor.yaml (80+ lines)
# - _helpers.tpl (200+ lines)
# Total: 1000+ lines minimum
```

**Cons:**
- ⚠️ Complex to maintain
- ⚠️ Easy to introduce bugs
- ⚠️ Drift from best practices
- ⚠️ Hard to review changes

## Maintenance Over Time

### Year 1

**Official Chart:**
- Week 1: Deploy with values file (1 hour)
- Month 3: Upgrade to 1.6.0 (30 minutes)
- Month 6: Upgrade to 1.7.0 (30 minutes)
- Month 9: Security patch (15 minutes)
- Month 12: Upgrade to 2.0.0 (1 hour)
- **Total time: ~3 hours**

**Custom Chart:**
- Week 1: Create custom chart (8 hours)
- Month 3: Manually update to 1.6.0 (4 hours)
- Month 6: Manually update to 1.7.0 (4 hours)
- Month 9: Apply security patch (2 hours)
- Month 12: Manually update to 2.0.0 (8 hours)
- **Total time: ~26 hours**

**Savings: 23 hours (8x faster with official chart!)**

## When to Use Custom Chart?

Only use custom chart if you need:
- ❌ **Non-standard deployment patterns** (very rare)
- ❌ **Heavily customized logic** (usually not needed)
- ❌ **Modifications to core resources** (risky)

**99% of use cases are covered by official chart with custom values!**

## Migration from Custom to Official Chart

If you already have a custom chart:

```bash
# 1. Extract your customizations to values file
# Look at what you changed from defaults

# 2. Create values file
cat > values-prod.yaml <<EOF
nginx-gateway:
  replicaCount: 3
  # ... your settings
EOF

# 3. Uninstall custom chart
helm uninstall my-custom-gateway -n nginx-gateway

# 4. Install official chart
helm install nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --version 1.5.0 \
  --namespace nginx-gateway \
  --values values-prod.yaml

# Done!
```

## Support and Documentation

### Official Chart

**Documentation:**
- ✅ Official NGINX docs
- ✅ GitHub releases with changelogs
- ✅ Community examples
- ✅ Best practices guides

**Support:**
- ✅ NGINX support (if you have subscription)
- ✅ GitHub issues
- ✅ Community Slack
- ✅ Stack Overflow

### Custom Chart

**Documentation:**
- ⚠️ You write and maintain
- ⚠️ Team knowledge required
- ⚠️ Limited examples

**Support:**
- ⚠️ Self-support only
- ⚠️ Community may not be familiar
- ⚠️ Harder to get help

## Conclusion

### Use Official Chart For:
- ✅ Production deployments
- ✅ Long-term maintenance
- ✅ Security compliance
- ✅ Easy upgrades
- ✅ Standard deployments
- ✅ **Your use case!**

### Use Custom Chart Only If:
- You have very specific requirements
- You have dedicated team to maintain it
- You understand the maintenance burden
- Official chart truly doesn't work (rare)

## Recommendation

**Go with Official Chart + Custom Values** 🎯

Your setup is perfect for this approach:
- Standard NodePort service ✅
- IPv6 dual-stack ✅
- Custom NGINX config (via values) ✅
- OpenTelemetry (via values) ✅
- HA setup (via values) ✅

Everything you need can be configured through values file!

## Quick Start

```bash
# Install official chart
helm install nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --version 1.5.0 \
  --namespace nginx-gateway \
  --create-namespace \
  --values helm/nginx-gateway-fabric-values/values-prod.yaml

# Deploy your routes
helm install application-routes ./helm/application-routes

# Upgrade in the future (easy!)
helm upgrade nginx-gateway-fabric \
  oci://ghcr.io/nginxinc/charts/nginx-gateway-fabric \
  --version 1.6.0 \
  --reuse-values
```

**Done! You now have an easily maintainable, officially supported deployment.** 🚀

---

**Bottom Line:** Custom charts are like maintaining your own fork of a popular project. Possible, but usually not worth it. Use the official chart with custom values instead!
