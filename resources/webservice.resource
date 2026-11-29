*** Settings ***
Documentation    PrestaShop webservice (REST API) with RequestsLibrary.
...              The API key is created directly in the database for the test run,
...              then deleted: no manual set-up in the back office is needed.

Resource         database.resource


*** Variables ***
${API_URL}        ${SHOP_URL}/api
${API_SESSION}    prestashop_api


*** Keywords ***
Create Webservice Key
    [Documentation]    Creates an active key with the given permissions, e.g. products:GET customers:GET.
    ...    Also switches the webservice on (PS_WEBSERVICE = 1). Returns the id of the key.
    [Arguments]    ${key}    @{permissions}
    VAR    ${sql}    INSERT INTO ps_webservice_account (`key`, description, class_name, is_module, active)
    ...    VALUES (%s, 'Robot Framework test key', 'WebserviceRequest', 0, 1)
    Execute Sql String    ${sql}    parameters=${{ ($key,) }}
    ${id}=    Get Single Value    SELECT id_webservice_account FROM ps_webservice_account WHERE `key` = %s    ${key}
    Execute Sql String    INSERT INTO ps_webservice_account_shop (id_webservice_account, id_shop) VALUES (%s, 1)
    ...    parameters=${{ ($id,) }}
    FOR    ${permission}    IN    @{permissions}
        ${resource}    ${method}=    Split String    ${permission}    :
        VAR    ${sql}    INSERT INTO ps_webservice_permission (resource, method, id_webservice_account)
        ...    VALUES (%s, %s, %s)
        Execute Sql String    ${sql}    parameters=${{ ($resource, $method, $id) }}
    END
    Set Configuration Value    PS_WEBSERVICE    1
    RETURN    ${id}

Delete Webservice Key
    [Arguments]    ${id}
    FOR    ${table}    IN    ps_webservice_permission    ps_webservice_account_shop    ps_webservice_account
        Execute Sql String    DELETE FROM ${table} WHERE id_webservice_account = %s    parameters=${{ ($id,) }}
    END

Disable Webservice Key
    [Arguments]    ${id}
    Execute Sql String    UPDATE ps_webservice_account SET active = 0 WHERE id_webservice_account = %s
    ...    parameters=${{ ($id,) }}

Enable Webservice Key
    [Arguments]    ${id}
    Execute Sql String    UPDATE ps_webservice_account SET active = 1 WHERE id_webservice_account = %s
    ...    parameters=${{ ($id,) }}

Open API Session
    [Documentation]    PrestaShop accepts the key as the user name of HTTP Basic authentication.
    [Arguments]    ${key}
    Create Session    ${API_SESSION}    ${API_URL}    auth=${{ ($key, '') }}
    ...    headers=${{ {'Output-Format': 'JSON'} }}

Get From API
    [Documentation]    GET a resource, check the status code, return the response.
    [Arguments]    ${path}    ${expected_status}=200    &{params}
    ${response}=    GET On Session    ${API_SESSION}    ${path}    params=${params}
    ...    expected_status=${expected_status}
    RETURN    ${response}
