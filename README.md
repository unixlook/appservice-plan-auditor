# App Service Plan Auditor

Herramienta de auditoría para Azure App Services.

Permite:

- Identificar WebApps asociadas a un App Service Plan
- Obtener outboundIpAddresses
- Obtener possibleOutboundIpAddresses
- Detectar divergencias entre WebApps
- Consolidar IPs para Firewall y NSG

---

## Requisitos

- Azure CLI
- jq
- Bash

---

## Uso

```bash
./scripts/ipaddress.sh "AppServiceProd"
```

---

## Documentación

Ver:

docs/appservice-plan-auditor.md
