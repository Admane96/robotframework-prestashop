*** Settings ***
Documentation    Business keywords for the shop front office (classic theme).
...              Tests speak the language of the business ("Add Product To Cart"),
...              the CSS selectors stay here, in one place.

Resource         common.resource


*** Variables ***
${PRODUCT_TILE}          .product-miniature
${PRODUCT_TILE_TITLE}    .product-miniature .product-title
${PRODUCT_TILE_PRICE}    .product-miniature .price
${PRODUCT_PAGE_PRICE}    .product-prices .current-price-value
${ADD_TO_CART_BUTTON}    button.add-to-cart
${CART_MODAL}            id=blockcart-modal
${CART_COUNT}            .blockcart .cart-products-count
${FORM_ERROR}            css=#content .help-block .alert-danger


*** Keywords ***
# ---------------------------------------------------------------- navigation

Go To Shop Page
    [Arguments]    ${path}=/
    Go To    ${SHOP_URL}${path}

Open Product Page
    [Documentation]    Opens the product page from its id: PrestaShop redirects to the canonical URL.
    [Arguments]    ${id_product}
    Go To    ${SHOP_URL}/index.php?id_product=${id_product}&controller=product
    Wait For Elements State    ${ADD_TO_CART_BUTTON}    visible

Open Category Page
    [Arguments]    ${id_category}
    Go To    ${SHOP_URL}/index.php?id_category=${id_category}&controller=category
    Wait For Elements State    id=js-product-list-top    visible

Search Catalog For
    [Documentation]    Types the words in the header search box and submits, like a customer.
    [Arguments]    ${words}
    Fill Text    css=#search_widget input[name="s"]    ${words}
    Keyboard Key    press    Enter
    Wait For Elements State    css=#main    visible

# ---------------------------------------------------------------- reading the catalog

Get Product Titles On Page
    ${titles}=    Get Texts    ${PRODUCT_TILE_TITLE}
    RETURN    ${titles}

Get Texts
    [Documentation]    Text of every element matching the selector (empty list if none).
    [Arguments]    ${selector}
    ${elements}=    Get Elements    ${selector}
    VAR    @{texts}    @{EMPTY}
    FOR    ${element}    IN    @{elements}
        ${text}=    Get Text    ${element}
        Append To List    ${texts}    ${text.strip()}
    END
    RETURN    ${texts}

Get Displayed Product Count
    [Documentation]    Reads the sentence "There are 11 products." / "There is 1 product." above a list.
    ${sentence}=    Get Text    css=#js-product-list-top p
    ${matches}=    Get Regexp Matches    ${sentence}    (\\d+) product    1
    Should Not Be Empty    ${matches}    No product count found in: ${sentence}
    RETURN    ${{ int($matches[0]) }}

Sort Product List By
    [Arguments]    ${label}
    Click    css=.products-sort-order .select-title
    Click    css=.products-sort-order .dropdown-menu a >> text="${label}"
    Wait For Elements State    css=.products-sort-order .select-title >> text="${label}"    visible

Get Product Page Price
    ${text}=    Get Text    ${PRODUCT_PAGE_PRICE}
    ${price}=    Parse Price    ${text}
    RETURN    ${price}

# ---------------------------------------------------------------- cart

Add Current Product To Cart
    [Arguments]    ${quantity}=1
    Fill Text    id=quantity_wanted    ${quantity}
    Click    ${ADD_TO_CART_BUTTON}
    Wait For Elements State    ${CART_MODAL}    visible
    Get Text    ${CART_MODAL} >> .product-quantity    contains    ${quantity}

Add Product To Cart
    [Arguments]    ${id_product}    ${quantity}=1
    Open Product Page    ${id_product}
    Add Current Product To Cart    ${quantity}
    Click    ${CART_MODAL} >> button.close
    Wait For Elements State    ${CART_MODAL}    hidden

Open Cart
    Go To    ${SHOP_URL}/cart?action=show
    Wait For Elements State    css=.cart-grid    visible

Get Cart Line Count
    ${count}=    Get Element Count    css=.cart-items .cart-item
    RETURN    ${count}

Get Cart Total
    ${text}=    Get Text    css=.cart-summary-totals .cart-total .value
    ${total}=    Parse Price    ${text}
    RETURN    ${total}

Get Cart Products Subtotal
    ${text}=    Get Text    id=cart-subtotal-products >> .value
    ${subtotal}=    Parse Price    ${text}
    RETURN    ${subtotal}

Remove First Cart Line
    ${before}=    Get Cart Line Count
    Click    css=.cart-items .cart-item >> nth=0 >> a.remove-from-cart
    Wait For Condition    Element Count    css=.cart-items .cart-item    ==    ${before - 1}

Apply Voucher
    [Arguments]    ${code}
    Click    css=.cart-voucher p.promo-code-button a.collapse-button
    Wait For Elements State    css=.cart-voucher input[name="discount_name"]    visible
    Fill Text    css=.cart-voucher input[name="discount_name"]    ${code}
    Click    css=.cart-voucher form button[type="submit"]

# ---------------------------------------------------------------- customer account

Open Login Page
    Go To    ${SHOP_URL}/login
    Wait For Elements State    id=login-form    visible

Log In As Customer
    [Arguments]    ${email}    ${password}
    Open Login Page
    Fill Text    css=#login-form input[name="email"]    ${email}
    Fill Secret    css=#login-form input[name="password"]    $password
    Click    id=submit-login

Customer Should Be Logged In As
    [Arguments]    ${full_name}
    Get Text    css=#_desktop_user_info .account    ==    ${full_name}
    Wait For Elements State    css=#_desktop_user_info a.logout    visible

Customer Should Not Be Logged In
    Wait For Elements State    css=#_desktop_user_info a[href*="login"] >> text=Sign in    visible

Fill Customer Identity Form
    [Documentation]    Same form on the registration page and in the first step of the checkout.
    [Arguments]    ${form}    ${firstname}    ${lastname}    ${email}    ${password}=${EMPTY}
    Check Checkbox    ${form} input[name="id_gender"][value="2"]
    Fill Text    ${form} input[name="firstname"]    ${firstname}
    Fill Text    ${form} input[name="lastname"]    ${lastname}
    Fill Text    ${form} input[name="email"]    ${email}
    IF    "${password}"
        Fill Secret    ${form} input[name="password"]    $password
    END
    Check Checkbox    ${form} input[name="customer_privacy"]
    Check Checkbox    ${form} input[name="psgdpr"]

Register New Customer
    [Arguments]    ${firstname}    ${lastname}    ${email}    ${password}
    Go To    ${SHOP_URL}/registration
    Fill Customer Identity Form    css=#customer-form    ${firstname}    ${lastname}    ${email}    ${password}
    Click    css=#customer-form button[type="submit"]

Log Out Customer
    Click    css=#_desktop_user_info a.logout
    Customer Should Not Be Logged In

# ---------------------------------------------------------------- checkout

Start Checkout
    Open Cart
    Click    css=.cart-detailed-actions a.btn-primary
    Wait For Elements State    css=section.checkout-step.-current    visible

Fill Personal Information As New Customer
    [Arguments]    ${firstname}    ${lastname}    ${email}    ${password}
    Fill Customer Identity Form    css=#checkout-personal-information-step #customer-form
    ...    ${firstname}    ${lastname}    ${email}    ${password}
    Click    css=#customer-form button[name="continue"]
    Current Checkout Step Should Be    checkout-addresses-step

Fill UK Delivery Address
    [Arguments]    ${firstname}    ${lastname}    ${address}    ${city}    ${postcode}
    Select Address Country    ${UK_COUNTRY_NAME}
    Fill Text    css=#checkout-addresses-step input[name="firstname"]    ${firstname}
    Fill Text    css=#checkout-addresses-step input[name="lastname"]    ${lastname}
    Fill Text    css=#checkout-addresses-step input[name="address1"]    ${address}
    Fill Text    css=#checkout-addresses-step input[name="city"]    ${city}
    Fill Text    css=#checkout-addresses-step input[name="postcode"]    ${postcode}
    Click    css=#checkout-addresses-step button[name="confirm-addresses"]
    Current Checkout Step Should Be    checkout-delivery-step

Select Address Country
    [Documentation]    Choosing the country makes an AJAX call that re-draws the whole address form
    ...    (UK addresses have no "State" field). Text typed before the new form is in place is lost,
    ...    so the keyword waits for the AJAX answer and for the old form to disappear.
    [Arguments]    ${country_name}
    ${form_redrawn}=    Promise To    Wait For Response    matcher=**action=addressForm**    timeout=20s
    Select Options By    css=#checkout-addresses-step select[name="id_country"]    text    ${country_name}
    Wait For    ${form_redrawn}
    Wait For Elements State    css=#checkout-addresses-step select[name="id_state"]    detached
    Wait For Load State    networkidle

Choose Carrier
    [Arguments]    ${carrier_name}
    Click    css=#checkout-delivery-step .delivery-option >> text="${carrier_name}"
    Click    css=#checkout-delivery-step button[name="confirmDeliveryOption"]
    Current Checkout Step Should Be    checkout-payment-step

Pay By Bank Wire And Place Order
    Click    css=#checkout-payment-step label >> text=Pay by bank wire
    Check Checkbox    id=conditions_to_approve[terms-and-conditions]
    Click    css=#payment-confirmation button[type="submit"]
    Wait For Elements State    id=content-hook_order_confirmation    visible    timeout=30s

Current Checkout Step Should Be
    [Arguments]    ${step_id}
    Wait For Elements State    css=section#${step_id}.-current    visible

Get Checkout Summary Total
    ${text}=    Get Text    css=#js-checkout-summary .cart-total .value
    ${total}=    Parse Price    ${text}
    RETURN    ${total}

Get Shipping Cost
    ${text}=    Get Text    id=cart-subtotal-shipping >> span.value
    ${shipping}=    Parse Price    ${text}
    RETURN    ${shipping}

Get Order Reference From Confirmation
    ${text}=    Get Text    id=order-reference-value
    ${matches}=    Get Regexp Matches    ${text}    [A-Z]{9}
    Should Not Be Empty    ${matches}    No order reference in: ${text}
    RETURN    ${matches}[0]

Get Confirmation Total
    ${text}=    Get Text    css=#order-items .order-confirmation-table tr.total-value td >> nth=1
    ${total}=    Parse Price    ${text}
    RETURN    ${total}
