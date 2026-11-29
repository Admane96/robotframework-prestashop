"""Small Python keyword library used by the Robot Framework suites.

Robot Framework turns every public function of this module into a keyword:
``parse_price`` becomes ``Parse Price``, ``price_with_tax`` becomes ``Price With Tax``...
Money is handled with ``Decimal`` so that 0.1 + 0.2 really equals 0.3.
"""

import re
import secrets
import string
import time
from decimal import ROUND_HALF_UP, Decimal

ROBOT_LIBRARY_SCOPE = "GLOBAL"

_CENT = Decimal("0.01")


def parse_price(text):
    """Turn a displayed price such as ``£1,234.50`` or ``Free`` into a Decimal."""
    value = str(text).strip()
    if value.lower() == "free":
        return Decimal("0.00")
    digits = re.sub(r"[^0-9.\-]", "", value)
    if not digits:
        raise ValueError(f"No price found in '{text}'")
    return Decimal(digits).quantize(_CENT, rounding=ROUND_HALF_UP)


def to_money(value):
    """Round any number (string, float, Decimal) to 2 decimals, half up."""
    return Decimal(str(value)).quantize(_CENT, rounding=ROUND_HALF_UP)


def price_with_tax(price_tax_excluded, tax_rate_percent):
    """Price as the shop displays it: price excl. tax x (1 + rate / 100), rounded to the cent."""
    price = Decimal(str(price_tax_excluded))
    rate = Decimal(str(tax_rate_percent))
    return (price * (Decimal("1") + rate / Decimal("100"))).quantize(_CENT, rounding=ROUND_HALF_UP)


def multiply_money(amount, quantity):
    return (Decimal(str(amount)) * int(quantity)).quantize(_CENT, rounding=ROUND_HALF_UP)


def add_money(*amounts):
    total = sum((Decimal(str(a)) for a in amounts), Decimal("0"))
    return total.quantize(_CENT, rounding=ROUND_HALF_UP)


def money_should_be_equal(actual, expected, message=None):
    """Fail unless both amounts are equal once rounded to the cent."""
    a, e = to_money(actual), to_money(expected)
    if a != e:
        raise AssertionError(message or f"Amount {a} is not equal to expected {e}")


def unique_email(prefix="robot"):
    """An e-mail address that has never been used before (timestamp + random part)."""
    stamp = time.strftime("%Y%m%d%H%M%S")
    suffix = secrets.token_hex(3)
    return f"{prefix}.{stamp}.{suffix}@example.com"


def unique_code(prefix="RF", length=6):
    alphabet = string.ascii_uppercase + string.digits
    return prefix + "".join(secrets.choice(alphabet) for _ in range(length))


def generate_webservice_key():
    """PrestaShop webservice keys are 32 characters, upper case letters and digits."""
    alphabet = string.ascii_uppercase + string.digits
    return "".join(secrets.choice(alphabet) for _ in range(32))


def list_should_be_sorted(values, order="ascending", key="text"):
    """Check that a list is sorted. ``key`` is ``text`` (case-insensitive) or ``money``."""
    if key == "money":
        items = [parse_price(v) for v in values]
    else:
        items = [str(v).strip().lower() for v in values]
    expected = sorted(items, reverse=(order == "descending"))
    if items != expected:
        raise AssertionError(f"List is not sorted {order}: {items}")
