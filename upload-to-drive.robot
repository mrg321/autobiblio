*** Settings ***
Documentation     Upload PDFs from results/decrypted to Google Drive when configured.
Library           Process
Library           OperatingSystem
Library           Collections
Resource          credentials.resource

*** Variables ***
${INPUT_DIR}      ${CURDIR}${/}results${/}decrypted
${UPLOAD_SCRIPT}  ${CURDIR}${/}vendor${/}google-drive${/}upload_to_drive.py

*** Tasks ***
Upload PDFs To Google Drive
    ${env_folder}=    Get Environment Variable    GOOGLE_DRIVE_FOLDER_ID    ${EMPTY}
    ${env_credentials}=    Get Environment Variable    GOOGLE_APPLICATION_CREDENTIALS    ${EMPTY}
    ${folder_id}=    Get Variable Value    ${GOOGLE_DRIVE_FOLDER_ID}    ${env_folder}
    ${credentials_path}=    Get Variable Value    ${GOOGLE_APPLICATION_CREDENTIALS}    ${env_credentials}
    &{upload_env}=    Create Dictionary    env:GOOGLE_DRIVE_FOLDER_ID=${folder_id}
    IF    $credentials_path
        Set To Dictionary    ${upload_env}    env:GOOGLE_APPLICATION_CREDENTIALS    ${credentials_path}
    END
    ${python}=    Evaluate    sys.executable    modules=sys
    ${result}=    Run Process
    ...    ${python}    -u    ${UPLOAD_SCRIPT}    ${INPUT_DIR}    &{upload_env}
    Log    ${result.stdout}    console=True
    Should Be Equal As Integers    ${result.rc}    0    ${result.stderr}
