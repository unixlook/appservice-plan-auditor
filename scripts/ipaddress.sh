#!/usr/bin/env bash

set -euo pipefail

PLAN_NAME="${1:-}"

if [[ -z "$PLAN_NAME" ]]; then
    echo
    echo "Uso:"
    echo "  ./ipaddress.sh \"NOMBRE_PLAN\""
    echo
    exit 1
fi

#
# Validaciones
#

command -v az >/dev/null 2>&1 || {
    echo "[ERROR] Azure CLI no instalado."
    exit 1
}

command -v jq >/dev/null 2>&1 || {
    echo "[ERROR] jq no instalado."
    exit 1
}

echo
echo "==============================================================="
echo " APP SERVICE PLAN AUDITOR"
echo "==============================================================="
echo
echo "Plan buscado: $PLAN_NAME"
echo

#
# Obtener App Service Plan ID
#

PLAN_ID=$(az appservice plan list \
    --query "[?name=='$PLAN_NAME'].id" \
    -o tsv)

if [[ -z "$PLAN_ID" ]]; then

    echo "[ERROR] Plan no encontrado."
    echo

    az appservice plan list \
    --query "[].name" \
    -o tsv

    exit 1
fi

echo "Plan ID:"
echo "$PLAN_ID"
echo

#
# Obtener WebApps
#

WEBAPPS=$(az webapp list -o json)

#
# Filtrar por appServicePlanId
#

MATCHING_APPS=$(echo "$WEBAPPS" | jq -c --arg PLAN_ID "$PLAN_ID" '
    .[]
    | select(
        .appServicePlanId != null
        and
        (
            (.appServicePlanId | ascii_downcase)
            ==
            ($PLAN_ID | ascii_downcase)
        )
    )
')

if [[ -z "$MATCHING_APPS" ]]; then

    echo "[ERROR] No se encontraron WebApps asociadas al plan."
    echo
    echo "DEBUG appServicePlanId detectados:"
    echo

    echo "$WEBAPPS" \
    | jq -r '
        .[]
        | select(.appServicePlanId != null)
        | .appServicePlanId
    ' \
    | sort -u

    echo
    exit 1
fi

declare -A UNIQUE_OUTBOUND
declare -A UNIQUE_POSSIBLE

REFERENCE=""
REFERENCE_APP=""

COUNT=0
DIVERGENCE=0

while IFS= read -r APP; do

    ((COUNT+=1))

    NAME=$(echo "$APP" | jq -r '.name')
    RG=$(echo "$APP" | jq -r '.resourceGroup')

    OUTBOUND=$(echo "$APP" | jq -r '.outboundIpAddresses // ""')
    POSSIBLE=$(echo "$APP" | jq -r '.possibleOutboundIpAddresses // ""')

    echo "---------------------------------------------------------------"
    echo "WebApp        : $NAME"
    echo "ResourceGroup : $RG"
    echo

    echo "Outbound IPs:"
    echo

    echo "$OUTBOUND" \
    | tr ',' '\n' \
    | sed '/^$/d' \
    | sed 's/^/  - /'

    echo
    echo "Possible Outbound IPs:"
    echo

    echo "$POSSIBLE" \
    | tr ',' '\n' \
    | sed '/^$/d' \
    | sed 's/^/  - /'

    echo

    #
    # Consolidar outbound
    #

    IFS=',' read -ra OUT_ARRAY <<< "$OUTBOUND"

    for ip in "${OUT_ARRAY[@]}"; do

        clean=$(echo "$ip" | xargs)

        [[ -n "$clean" ]] && UNIQUE_OUTBOUND["$clean"]=1

    done

    #
    # Consolidar possible outbound
    #

    IFS=',' read -ra POSS_ARRAY <<< "$POSSIBLE"

    for ip in "${POSS_ARRAY[@]}"; do

        clean=$(echo "$ip" | xargs)

        [[ -n "$clean" ]] && UNIQUE_POSSIBLE["$clean"]=1

    done

    #
    # Detectar divergencias
    #

    SORTED=$(echo "$POSSIBLE" \
        | tr ',' '\n' \
        | sort -V \
        | tr '\n' ',')

    if [[ -z "$REFERENCE" ]]; then

        REFERENCE="$SORTED"
        REFERENCE_APP="$NAME"

    else

        if [[ "$SORTED" != "$REFERENCE" ]]; then

            DIVERGENCE=1

            echo
            echo "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!"
            echo " DIVERGENCE DETECTED"
            echo "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!"
            echo
            echo "Reference App : $REFERENCE_APP"
            echo "Different App : $NAME"
            echo

        fi
    fi

done <<< "$MATCHING_APPS"

echo
echo "==============================================================="
echo " SUMMARY"
echo "==============================================================="
echo

echo "Total WebApps encontradas: $COUNT"
echo

echo "---------------------------------------------------------------"
echo " CONSOLIDATED POSSIBLE OUTBOUND IPs"
echo "---------------------------------------------------------------"
echo

for ip in "${!UNIQUE_POSSIBLE[@]}"; do
    echo "$ip"
done | sort -V

echo

echo "---------------------------------------------------------------"
echo " FIREWALL / NSG RECOMMENDATION"
echo "---------------------------------------------------------------"
echo

for ip in "${!UNIQUE_POSSIBLE[@]}"; do
    echo "$ip"
done | sort -V | paste -sd ',' -

echo
echo

if [[ "$DIVERGENCE" -eq 0 ]]; then

    echo "[OK] Todas las WebApps comparten el mismo pool de IPs."

else

    echo "[WARNING] Se detectaron divergencias entre WebApps."

fi

echo
echo "==============================================================="
echo " AUDIT COMPLETE"
echo "==============================================================="
echo
