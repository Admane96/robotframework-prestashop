*** Settings ***
Documentation     Catalog seen by a visitor: home page, categories, search, sorting, prices and stock.
...               Each UI observation is compared with what the MySQL database says.

Resource          ../resources/storefront.resource
Resource          ../resources/database.resource

Suite Setup       Open Test Browser
Suite Teardown    Close Browser    ALL
Test Setup        Open Fresh Shop Context
Test Teardown     Close Test Context

Test Tags         catalog    ui


*** Test Cases ***
TC-C01 Home page shows as many popular products as configured
    [Documentation]    The "Popular products" block displays the products of one category,
    ...    limited by the setting HOME_FEATURED_NBR. Both values are read from the database.
    [Tags]    smoke    sql
    ${limit}=    Get Configuration Value    HOME_FEATURED_NBR
    ${id_category}=    Get Configuration Value    HOME_FEATURED_CAT
    ${available}=    Count Active Products In Category    ${id_category}
    ${expected}=    Evaluate    min(int($limit), int($available))
    Get Element Count    css=section.featured-products >> nth=0 >> ${PRODUCT_TILE}    ==    ${expected}

TC-C02 Category page counts the same products as the database
    [Documentation]    "There are N products" in the Accessories category must match the products
    ...    linked to that category (or to its sub-categories) in ps_category_product.
    [Tags]    sql
    ${id_category}=    Get Category Id By Name    Accessories
    VAR    ${sql}    SELECT COUNT(DISTINCT cp.id_product) FROM ps_category_product cp
    ...    JOIN ps_category c ON c.id_category = cp.id_category
    ...    JOIN ps_category parent ON parent.id_category = %s
    ...    JOIN ps_product_shop ps ON ps.id_product = cp.id_product AND ps.id_shop = 1 AND ps.active = 1
    ...    WHERE c.nleft >= parent.nleft AND c.nright <= parent.nright
    ${expected}=    Get Single Value    ${sql}    ${id_category}
    Open Category Page    ${id_category}
    ${displayed}=    Get Displayed Product Count
    Should Be Equal As Integers    ${displayed}    ${expected}

TC-C03 Search returns only products whose name contains the word
    [Documentation]    Searching "mug" must list every product with "mug" in its name, and nothing else.
    [Tags]    smoke    sql    search
    VAR    ${sql}    SELECT COUNT(*) FROM ps_product_lang pl
    ...    JOIN ps_product_shop ps ON ps.id_product = pl.id_product AND ps.id_shop = 1 AND ps.active = 1
    ...    WHERE pl.id_lang = 1 AND pl.name LIKE %s
    ${expected}=    Get Single Value    ${sql}    %mug%
    Search Catalog For    mug
    ${titles}=    Get Product Titles On Page
    Length Should Be    ${titles}    ${expected}
    FOR    ${title}    IN    @{titles}
        Should Contain    ${title}    mug    ignore_case=True
    END

TC-C04 Search with fuzzy matching disabled finds nothing for an unknown word
    [Documentation]    With PS_SEARCH_FUZZY switched off in the database, a word that no product contains
    ...    must give the "no matches" message. The setting is restored afterwards.
    [Tags]    sql    search
    [Setup]    Run Keywords    Open Fresh Shop Context    AND    Set Configuration Value    PS_SEARCH_FUZZY    0
    Search Catalog For    qwerty
    Get Text    css=#main    contains    No matches were found for your search
    Get Element Count    ${PRODUCT_TILE}    ==    0
    [Teardown]    Run Keywords    Set Configuration Value    PS_SEARCH_FUZZY    1    AND    Close Test Context

TC-C05 Sorting by price from low to high
    [Tags]    sorting
    ${id_category}=    Get Category Id By Name    Accessories
    Open Category Page    ${id_category}
    Sort Product List By    Price, low to high
    ${prices}=    Get Texts    ${PRODUCT_TILE_PRICE}
    List Should Be Sorted    ${prices}    ascending    key=money

TC-C06 Sorting by name from Z to A
    [Tags]    sorting
    ${id_category}=    Get Category Id By Name    Accessories
    Open Category Page    ${id_category}
    Sort Product List By    Name, Z to A
    ${names}=    Get Product Titles On Page
    List Should Be Sorted    ${names}    descending

TC-C07 Product page price includes UK VAT
    [Documentation]    Data-driven: for each product, displayed price = database price excl. tax x (1 + UK VAT).
    ...    The tax rate itself is read from the tax rules of the product, not hard-coded.
    [Tags]    smoke    sql    price
    [Template]    Displayed Price Should Match Database
    Mug The best is yet to come
    Mountain fox notebook
    Brown bear cushion
    Today is a good day Framed poster

TC-C08 Out-of-stock product cannot be added to the cart
    [Documentation]    The stock of a product is set to 0 directly in ps_stock_available.
    ...    The product page must show it and disable the "Add to cart" button. Stock is restored afterwards.
    [Tags]    sql    stock
    ${id_product}=    Get Product Id By Name    Mug Today is a good day
    ${initial_stock}=    Get Product Stock    ${id_product}
    Set Product Stock    ${id_product}    0
    TRY
        Open Product Page    ${id_product}
        Get Text    id=product-availability    contains    Out-of-Stock
        Get Element States    ${ADD_TO_CART_BUTTON}    contains    disabled
    FINALLY
        Set Product Stock    ${id_product}    ${initial_stock}
    END


*** Keywords ***
Displayed Price Should Match Database
    [Arguments]    ${product_name}
    ${id_product}=    Get Product Id By Name    ${product_name}
    ${price_excl}=    Get Product Price Excluding Tax    ${id_product}
    ${rate}=    Get UK Tax Rate For Product    ${id_product}
    ${expected}=    Price With Tax    ${price_excl}    ${rate}
    Open Product Page    ${id_product}
    ${displayed}=    Get Product Page Price
    Money Should Be Equal    ${displayed}    ${expected}
    ...    ${product_name}: displayed ${displayed}, expected ${expected} (${price_excl} + ${rate}% VAT)
