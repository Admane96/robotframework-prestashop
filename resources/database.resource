*** Settings ***
Documentation    SQL keywords. Every query uses parameters (%s) instead of string concatenation,
...              the same protection against SQL injection that a real application should use.

Resource         common.resource


*** Keywords ***
Get Single Value
    [Documentation]    Run a query that returns one row and one column, and return that value.
    [Arguments]    ${sql}    @{parameters}
    ${rows}=    Query    ${sql}    parameters=${parameters}
    Length Should Be    ${rows}    1    Expected exactly one row for: ${sql}
    RETURN    ${rows}[0][0]

Get Configuration Value
    [Arguments]    ${name}
    VAR    ${sql}    SELECT value FROM ps_configuration WHERE name = %s AND id_shop IS NULL AND id_shop_group IS NULL
    ${value}=    Get Single Value    ${sql}    ${name}
    RETURN    ${value}

Set Configuration Value
    [Documentation]    Changes a shop setting directly in the database, like the back office would.
    ...    Some settings (PS_WEBSERVICE...) have no row until they are saved once: insert it then.
    [Arguments]    ${name}    ${value}
    ${exists}=    Get Single Value    SELECT COUNT(*) FROM ps_configuration WHERE name = %s    ${name}
    IF    ${exists} > 0
        Execute Sql String    UPDATE ps_configuration SET value = %s, date_upd = NOW() WHERE name = %s
        ...    parameters=${{ ($value, $name) }}
    ELSE
        VAR    ${sql}    INSERT INTO ps_configuration (name, value, date_add, date_upd)
        ...    VALUES (%s, %s, NOW(), NOW())
        Execute Sql String    ${sql}    parameters=${{ ($name, $value) }}
    END

Get Product Id By Name
    [Arguments]    ${name}
    VAR    ${sql}    SELECT id_product FROM ps_product_lang WHERE name = %s AND id_lang = 1 AND id_shop = 1
    ${id}=    Get Single Value    ${sql}    ${name}
    RETURN    ${id}

Get Product Price Excluding Tax
    [Arguments]    ${id_product}
    VAR    ${sql}    SELECT price FROM ps_product_shop WHERE id_product = %s AND id_shop = 1
    ${price}=    Get Single Value    ${sql}    ${id_product}
    RETURN    ${price}

Get UK Tax Rate For Product
    [Documentation]    Follows the tax chain: product -> tax rules group -> rule for the UK -> tax rate.
    [Arguments]    ${id_product}
    VAR    ${sql}    SELECT t.rate FROM ps_product_shop ps
    ...    JOIN ps_tax_rule tr ON tr.id_tax_rules_group = ps.id_tax_rules_group
    ...    JOIN ps_country c ON c.id_country = tr.id_country AND c.iso_code = 'GB'
    ...    JOIN ps_tax t ON t.id_tax = tr.id_tax
    ...    WHERE ps.id_product = %s AND ps.id_shop = 1
    ${rate}=    Get Single Value    ${sql}    ${id_product}
    RETURN    ${rate}

Get Product Stock
    [Arguments]    ${id_product}
    VAR    ${sql}    SELECT quantity FROM ps_stock_available WHERE id_product = %s AND id_product_attribute = 0
    ${quantity}=    Get Single Value    ${sql}    ${id_product}
    RETURN    ${quantity}

Set Product Stock
    [Arguments]    ${id_product}    ${quantity}
    Execute Sql String
    ...    UPDATE ps_stock_available SET quantity = %s WHERE id_product = %s AND id_product_attribute = 0
    ...    parameters=${{ (int($quantity), int($id_product)) }}

Count Active Products In Category
    [Arguments]    ${id_category}
    VAR    ${sql}    SELECT COUNT(DISTINCT cp.id_product) FROM ps_category_product cp
    ...    JOIN ps_product_shop ps ON ps.id_product = cp.id_product AND ps.id_shop = 1
    ...    WHERE cp.id_category = %s AND ps.active = 1 AND ps.visibility IN ('both', 'catalog')
    ${count}=    Get Single Value    ${sql}    ${id_category}
    RETURN    ${count}

Get Category Id By Name
    [Arguments]    ${name}
    VAR    ${sql}    SELECT id_category FROM ps_category_lang WHERE name = %s AND id_lang = 1 AND id_shop = 1
    ${id}=    Get Single Value    ${sql}    ${name}
    RETURN    ${id}

Customer Should Exist In Database
    [Arguments]    ${email}
    Check Row Count    SELECT id_customer FROM ps_customer WHERE email = %s AND deleted = 0
    ...    ==    1    parameters=${{ ($email,) }}

Get Customer Row
    [Documentation]    Returns the customer as a dictionary: ${customer}[firstname], ${customer}[passwd]...
    [Arguments]    ${email}
    ${rows}=    Query    SELECT * FROM ps_customer WHERE email = %s AND deleted = 0
    ...    parameters=${{ ($email,) }}    return_dict=True
    Length Should Be    ${rows}    1
    RETURN    ${rows}[0]

Get Order Row By Reference
    [Arguments]    ${reference}
    ${rows}=    Query    SELECT * FROM ps_orders WHERE reference = %s
    ...    parameters=${{ ($reference,) }}    return_dict=True
    Length Should Be    ${rows}    1    Order ${reference} should be stored exactly once
    RETURN    ${rows}[0]

Get Order State Name
    [Arguments]    ${id_order_state}
    VAR    ${sql}    SELECT name FROM ps_order_state_lang WHERE id_order_state = %s AND id_lang = 1
    ${name}=    Get Single Value    ${sql}    ${id_order_state}
    RETURN    ${name}

Get Order State Id By Name
    [Arguments]    ${name}
    VAR    ${sql}    SELECT id_order_state FROM ps_order_state_lang WHERE name = %s AND id_lang = 1
    ${id}=    Get Single Value    ${sql}    ${name}
    RETURN    ${id}

Create Percentage Voucher
    [Documentation]    Inserts a cart rule (voucher code) directly in the database and returns its id.
    ...    PS_CART_RULE_FEATURE_ACTIVE must also be switched on: the back office does it silently
    ...    when the first cart rule is created, an SQL insert does not.
    [Arguments]    ${code}    ${percent}
    VAR    ${sql}    INSERT INTO ps_cart_rule
    ...    (id_customer, date_from, date_to, description, quantity, quantity_per_user, priority,
    ...    partial_use, code, minimum_amount, minimum_amount_tax, minimum_amount_currency,
    ...    minimum_amount_shipping, free_shipping, reduction_percent, reduction_amount,
    ...    reduction_product, active, date_add, date_upd)
    ...    VALUES (0, NOW() - INTERVAL 1 DAY, NOW() + INTERVAL 1 DAY, 'Created by Robot Framework',
    ...    10, 10, 1, 0, %s, 0, 0, 1, 0, 0, %s, 0, 0, 1, NOW(), NOW())
    Execute Sql String    ${sql}    parameters=${{ ($code, $percent) }}
    ${id}=    Get Single Value    SELECT id_cart_rule FROM ps_cart_rule WHERE code = %s    ${code}
    Execute Sql String    INSERT INTO ps_cart_rule_lang (id_cart_rule, id_lang, name) VALUES (%s, 1, %s)
    ...    parameters=${{ ($id, f"Robot {$percent}% off") }}
    Set Configuration Value    PS_CART_RULE_FEATURE_ACTIVE    1
    RETURN    ${id}

Delete Voucher
    [Arguments]    ${id_cart_rule}
    Execute Sql String    DELETE FROM ps_cart_rule_lang WHERE id_cart_rule = %s    parameters=${{ ($id_cart_rule,) }}
    Execute Sql String    DELETE FROM ps_cart_rule WHERE id_cart_rule = %s    parameters=${{ ($id_cart_rule,) }}

Get Carrier Id By Name
    [Arguments]    ${carrier_name}
    ${id}=    Get Single Value    SELECT id_carrier FROM ps_carrier WHERE name = %s AND deleted = 0
    ...    ${carrier_name}
    RETURN    ${id}

Get Zone Id Of Country
    [Arguments]    ${iso_code}
    ${id}=    Get Single Value    SELECT id_zone FROM ps_country WHERE iso_code = %s    ${iso_code}
    RETURN    ${id}

Count Carriers Delivering Zone
    [Arguments]    ${id_zone}
    VAR    ${sql}    SELECT COUNT(*) FROM ps_carrier_zone cz
    ...    JOIN ps_carrier c ON c.id_carrier = cz.id_carrier AND c.active = 1 AND c.deleted = 0
    ...    WHERE cz.id_zone = %s
    ${count}=    Get Single Value    ${sql}    ${id_zone}
    RETURN    ${count}

Make Carrier Deliver Zone
    [Documentation]    Links a carrier to a zone and copies its price grid from another zone,
    ...    exactly what "Shipping > Carriers > Edit" does in the back office.
    [Arguments]    ${id_carrier}    ${id_zone}    ${copy_prices_from_zone}=1
    Execute Sql String    INSERT INTO ps_carrier_zone (id_carrier, id_zone) VALUES (%s, %s)
    ...    parameters=${{ ($id_carrier, $id_zone) }}
    VAR    ${sql}    INSERT INTO ps_delivery
    ...    (id_shop, id_shop_group, id_carrier, id_range_price, id_range_weight, id_zone, price)
    ...    SELECT id_shop, id_shop_group, id_carrier, id_range_price, id_range_weight, %s, price
    ...    FROM ps_delivery WHERE id_carrier = %s AND id_zone = %s
    Execute Sql String    ${sql}    parameters=${{ ($id_zone, $id_carrier, $copy_prices_from_zone) }}

Remove Carrier From Zone
    [Arguments]    ${id_carrier}    ${id_zone}
    Execute Sql String    DELETE FROM ps_carrier_zone WHERE id_carrier = %s AND id_zone = %s
    ...    parameters=${{ ($id_carrier, $id_zone) }}
    Execute Sql String    DELETE FROM ps_delivery WHERE id_carrier = %s AND id_zone = %s
    ...    parameters=${{ ($id_carrier, $id_zone) }}

Get Carrier Price Excluding Tax
    [Documentation]    Shipping price before VAT = price of the first range of the carrier grid for the zone
    ...    + the shop handling fee (PS_SHIPPING_HANDLING) when the carrier has "shipping_handling" on.
    [Arguments]    ${id_carrier}    ${id_zone}
    VAR    ${sql}    SELECT price FROM ps_delivery WHERE id_carrier = %s AND id_zone = %s
    ...    ORDER BY id_range_price, id_range_weight LIMIT 1
    ${grid_price}=    Get Single Value    ${sql}    ${id_carrier}    ${id_zone}
    ${uses_handling}=    Get Single Value    SELECT shipping_handling FROM ps_carrier WHERE id_carrier = %s
    ...    ${id_carrier}
    ${handling}=    Get Configuration Value    PS_SHIPPING_HANDLING
    ${price}=    Evaluate    $grid_price + (decimal.Decimal($handling) if int($uses_handling) else 0)
    ...    modules=decimal
    RETURN    ${price}
