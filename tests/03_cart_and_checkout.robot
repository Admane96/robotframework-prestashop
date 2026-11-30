*** Settings ***
Documentation     Cart, voucher and the full checkout, followed by SQL checks of the stored order.
...
...               Environment preparation: a fresh PrestaShop installed for the United Kingdom has
...               no carrier delivering the UK zone (see DEFECT-2 in 07_known_defects.robot).
...               The suite links "My carrier" to that zone through SQL, and removes the link at the end.

Resource          ../resources/storefront.resource
Resource          ../resources/database.resource

Suite Setup       Prepare Shop For UK Orders
Suite Teardown    Restore Shop Configuration
Test Setup        Open Fresh Shop Context
Test Teardown     Close Test Context

Test Tags         checkout    ui


*** Variables ***
${CARRIER}          My carrier
${MUG}              Mug The best is yet to come
${NOTEBOOK}         Mountain fox notebook
${PASSWORD}         Robot-Framework-2026!
${AWAITING_WIRE}    Awaiting bank wire payment


*** Test Cases ***
TC-K01 Cart total is the sum of quantity x unit price including VAT
    [Tags]    smoke    sql    price
    ${mug_id}=    Get Product Id By Name    ${MUG}
    ${notebook_id}=    Get Product Id By Name    ${NOTEBOOK}
    ${mug_price}=    Expected Price Including VAT    ${mug_id}
    ${notebook_price}=    Expected Price Including VAT    ${notebook_id}
    Add Product To Cart    ${mug_id}    quantity=2
    Add Product To Cart    ${notebook_id}    quantity=3
    Open Cart
    ${expected}=    Add Money    ${{ $mug_price * 2 }}    ${{ $notebook_price * 3 }}
    ${subtotal}=    Get Cart Products Subtotal
    Money Should Be Equal    ${subtotal}    ${expected}
    Get Text    css=.blockcart .cart-products-count    contains    5

TC-K02 Removing the last product empties the cart
    [Tags]    smoke
    ${mug_id}=    Get Product Id By Name    ${MUG}
    Add Product To Cart    ${mug_id}
    Open Cart
    ${lines}=    Get Cart Line Count
    Should Be Equal As Integers    ${lines}    1
    Remove First Cart Line
    Get Text    css=.cart-grid-body .cart-overview    contains    There are no more items in your cart

TC-K03 Percentage voucher created in the database is applied in the cart
    [Documentation]    A 10% voucher is inserted with SQL, applied in the cart, then deleted.
    [Tags]    sql    voucher
    ${code}=    Unique Code    RF
    ${voucher_id}=    Create Percentage Voucher    ${code}    10
    TRY
        ${mug_id}=    Get Product Id By Name    ${MUG}
        Add Product To Cart    ${mug_id}    quantity=2
        Open Cart
        ${subtotal}=    Get Cart Products Subtotal
        Apply Voucher    ${code}
        Wait For Elements State    css=.promo-name .cart-summary-line >> text=Robot 10% off    visible
        ${discount_text}=    Get Text    css=#cart-subtotal-discount .value
        ${discount}=    Parse Price    ${discount_text}
        ${ten_percent}=    To Money    ${{ $subtotal * decimal.Decimal("0.10") }}
        Money Should Be Equal    ${discount}    ${{ -$ten_percent }}
        ${shipping}=    Get Shipping Cost
        ${total}=    Get Cart Total
        Money Should Be Equal    ${total}    ${{ $subtotal + $discount + $shipping }}
    FINALLY
        Delete Voucher    ${voucher_id}
    END

TC-K04 Invalid voucher code is rejected
    [Tags]    negative    voucher
    ${code}=    Unique Code    RF
    ${voucher_id}=    Create Percentage Voucher    ${code}    10
    TRY
        ${mug_id}=    Get Product Id By Name    ${MUG}
        Add Product To Cart    ${mug_id}
        Open Cart
        ${total_before}=    Get Cart Total
        Apply Voucher    DOES-NOT-EXIST
        Get Text    css=.cart-voucher .js-error-text    contains    does not exist
        ${total_after}=    Get Cart Total
        Money Should Be Equal    ${total_after}    ${total_before}
    FINALLY
        Delete Voucher    ${voucher_id}
    END

TC-K05 Guest checkout creates the order exactly as shown to the customer
    [Documentation]    End-to-end: cart -> new customer -> UK address -> carrier -> bank wire -> confirmation.
    ...    Then the database must hold the same order: same total, same lines, right status,
    ...    right customer and address, and the stock must have decreased.
    [Tags]    smoke    sql    e2e
    ${mug_id}=    Get Product Id By Name    ${MUG}
    ${stock_before}=    Get Product Stock    ${mug_id}
    ${email}=    Unique Email    checkout
    Add Product To Cart    ${mug_id}    quantity=2
    Start Checkout
    Fill Personal Information As New Customer    Amine    Checkout    ${email}    ${PASSWORD}
    Fill UK Delivery Address    Amine    Checkout    221B Baker Street    London    NW1 6XE
    Choose Carrier    ${CARRIER}
    ${shown_total}=    Get Checkout Summary Total
    ${shown_shipping}=    Get Shipping Cost
    Pay By Bank Wire And Place Order
    ${reference}=    Get Order Reference From Confirmation
    Log    Order ${reference}: ${shown_total} incl. ${shown_shipping} shipping    console=True

    # ----- what the database stored
    ${order}=    Get Order Row By Reference    ${reference}
    Money Should Be Equal    ${order}[total_paid_tax_incl]    ${shown_total}
    Money Should Be Equal    ${order}[total_shipping_tax_incl]    ${shown_shipping}
    ${state}=    Get Order State Name    ${order}[current_state]
    Should Be Equal    ${state}    ${AWAITING_WIRE}
    Should Be Equal    ${order}[module]    ps_wirepayment

    ${customer}=    Get Customer Row    ${email}
    Should Be Equal As Integers    ${order}[id_customer]    ${customer}[id_customer]
    ${country}=    Get Single Value
    ...    SELECT c.iso_code FROM ps_address a JOIN ps_country c USING (id_country) WHERE a.id_address = %s
    ...    ${order}[id_address_delivery]
    Should Be Equal    ${country}    GB

    ${lines}=    Query    SELECT product_id, product_quantity FROM ps_order_detail WHERE id_order = %s
    ...    parameters=${{ ($order['id_order'],) }}
    Length Should Be    ${lines}    1
    Should Be Equal As Integers    ${lines}[0][0]    ${mug_id}
    Should Be Equal As Integers    ${lines}[0][1]    2

    ${stock_after}=    Get Product Stock    ${mug_id}
    Should Be Equal As Integers    ${stock_after}    ${stock_before - 2}

TC-K06 Shipping cost shown at checkout matches the carrier price grid
    [Documentation]    Displayed shipping = (price of the carrier range in ps_delivery + handling fee) + VAT.
    ...    The handling fee was discovered by this test: see "Problems met" in the docs.
    [Tags]    sql    price
    ${mug_id}=    Get Product Id By Name    ${MUG}
    Add Product To Cart    ${mug_id}
    ${email}=    Unique Email    shipping
    Start Checkout
    Fill Personal Information As New Customer    Amine    Shipping    ${email}    ${EMPTY}
    Fill UK Delivery Address    Amine    Shipping    10 Downing Street    London    SW1A 2AA
    Choose Carrier    ${CARRIER}
    ${shown_shipping}=    Get Shipping Cost
    ${carrier_price}=    Get Carrier Price Excluding Tax    ${CARRIER_ID}    ${UK_ZONE_ID}
    ${expected}=    Price With Tax    ${carrier_price}    ${UK_VAT_RATE}
    Money Should Be Equal    ${shown_shipping}    ${expected}


*** Keywords ***
Prepare Shop For UK Orders
    Open Test Browser
    ${found_carrier}=    Get Carrier Id By Name    ${CARRIER}
    ${found_zone}=    Get Zone Id Of Country    GB
    VAR    ${CARRIER_ID}    ${found_carrier}    scope=SUITE
    VAR    ${UK_ZONE_ID}    ${found_zone}    scope=SUITE
    ${already}=    Get Single Value
    ...    SELECT COUNT(*) FROM ps_carrier_zone WHERE id_carrier = %s AND id_zone = %s
    ...    ${found_carrier}    ${found_zone}
    VAR    ${CARRIER_ADDED_BY_SUITE}    ${{ int($already) == 0 }}    scope=SUITE
    IF    ${CARRIER_ADDED_BY_SUITE}
        Make Carrier Deliver Zone    ${found_carrier}    ${found_zone}
    END

Restore Shop Configuration
    IF    ${CARRIER_ADDED_BY_SUITE}
        Remove Carrier From Zone    ${CARRIER_ID}    ${UK_ZONE_ID}
    END
    Close Browser    ALL

Expected Price Including VAT
    [Arguments]    ${id_product}
    ${price}=    Get Product Price Excluding Tax    ${id_product}
    ${rate}=    Get UK Tax Rate For Product    ${id_product}
    ${with_tax}=    Price With Tax    ${price}    ${rate}
    RETURN    ${with_tax}
