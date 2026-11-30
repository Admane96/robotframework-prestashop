*** Settings ***
Documentation     Top-level suite: waits for the shop, opens the database connection once for all suites,
...               keeps one language only and switches e-mails off (a test environment has no mail server).

Resource          ../resources/database.resource

Suite Setup       Prepare Test Run
Suite Teardown    Finish Test Run


*** Keywords ***
Prepare Test Run
    Wait Until Shop Is Ready
    Connect To Shop Database
    # The UK localization pack installs a second language ("gb", British English). With two active
    # languages every URL gets a language prefix (/en/login), so only the default language is kept.
    ${default_language}=    Get Configuration Value    PS_LANG_DEFAULT
    ${rows}=    Query    SELECT id_lang FROM ps_lang WHERE active = 1 AND id_lang <> %s
    ...    parameters=${{ ($default_language,) }}
    ${extra_languages}=    Evaluate    [row[0] for row in $rows]
    VAR    ${DISABLED_LANGUAGES}    ${extra_languages}    scope=SUITE
    FOR    ${id_lang}    IN    @{extra_languages}
        Execute Sql String    UPDATE ps_lang SET active = 0 WHERE id_lang = %s    parameters=${{ ($id_lang,) }}
    END
    # PS_MAIL_METHOD = 3 means "never send e-mails". Without it, every action that e-mails the
    # customer (order status change...) ends with an error message although the action worked.
    ${mail_method}=    Get Configuration Value    PS_MAIL_METHOD
    VAR    ${ORIGINAL_MAIL_METHOD}    ${mail_method}    scope=SUITE
    Set Configuration Value    PS_MAIL_METHOD    3

Finish Test Run
    Run Keyword And Ignore Error    Set Configuration Value    PS_MAIL_METHOD    ${ORIGINAL_MAIL_METHOD}
    FOR    ${id_lang}    IN    @{DISABLED_LANGUAGES}
        Run Keyword And Ignore Error    Execute Sql String
        ...    UPDATE ps_lang SET active = 1 WHERE id_lang = %s    parameters=${{ ($id_lang,) }}
    END
    Disconnect From All Databases
