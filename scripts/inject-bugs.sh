#!/bin/bash
# Re-inject all demo scenario bugs into the working tree.
# Safe to run multiple times (idempotent).
# Run from the repo root: ./scripts/inject-bugs.sh

set -e
cd "$(dirname "$0")/.."

python3 - <<'PYEOF'
import sys

def patch(path, old, new, label):
    with open(path) as f:
        content = f.read()
    if old in content:
        with open(path, "w") as f:
            f.write(content.replace(old, new, 1))
        print(f"  injected : {label}")
    elif new in content:
        print(f"  already  : {label}")
    else:
        print(f"  NOT FOUND: {label} — check the file manually", file=sys.stderr)

print("\n── Scenario 2: discounts.py ──────────────────────────────────────────")

patch(
    "services/discounts/discounts.py",
    "filter_by(code=discount_code)",
    "filter_by(codee=discount_code)",
    "codee typo in filter_by"
)

patch(
    "services/discounts/discounts.py",
    '            logger.error(\n                "An error occurred while getting discount.",',
    '            logger.info(\n                "An error occurred while getting discount.",',
    "logger.error → logger.info (hide stack trace)"
)

print("\n── Scenario 2: CheckoutSidebarView.tsx ───────────────────────────────")

patch(
    "services/frontend/components/checkout/CheckoutSidebarView/CheckoutSidebarView.tsx",
    "      datadogRum.addError(err, {\n        discount_code: discountInput,\n      })",
    "      console.log('discount error', err)",
    "datadogRum.addError → console.log (drop RUM tracking)"
)

print("\n── Scenario 1: ProductSidebar.tsx ────────────────────────────────────")

ATTRIBUTION_BLOCK = """    try {
      const campaignId = product.campaign.id.toUpperCase()
    } catch (err) {
      datadogRum.addError(err as Error, {
        context: 'addToCart:attribution',
        productId: product.id,
        productSlug: product.slug,
      })
      return
    }

    """

patch(
    "services/frontend/components/product/ProductSidebar/ProductSidebar.tsx",
    "    setLoading(true)",
    ATTRIBUTION_BLOCK + "setLoading(true)",
    "attribution block (crashes Add to Cart, silently returns)"
)

print()
PYEOF

echo "── Restarting discounts service ──────────────────────────────────────"
docker compose -f docker-compose.dev.yml restart discounts 2>&1 | grep -E "Container|error" || true

echo ""
echo "Done. All demo bugs are injected."
echo "Frontend (Next.js) hot-reloads automatically — no restart needed."
echo ""
echo "Bug status:"
echo "  Scenario 1 — Add to Cart broken (ProductSidebar.tsx)"
echo "  Scenario 2 — Discount codes return 500 (discounts.py x2 + CheckoutSidebarView.tsx)"
