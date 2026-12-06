*** Settings ***
Documentation     Convierte los PDF y copia los EPUB de results/decrypted.
...               No falla si no hay archivos PDF ni EPUB.
Library           OperatingSystem
Library           Collections

*** Variables ***
${ROOT_DIR}       ${CURDIR}
${INPUT_DIR}      ${ROOT_DIR}${/}results${/}decrypted
${OUTPUT_FOLDER}     ${ROOT_DIR}${/}results${/}txt
${MARKDOWN_OUTPUT_FOLDER}    ${ROOT_DIR}${/}results${/}md
# Activar con --variable RICH_MARKDOWN:True
${RICH_MARKDOWN}     ${FALSE}
${EPUB_OUTPUT_FOLDER}    ${ROOT_DIR}${/}results${/}epub
${CONVERTER}      ${ROOT_DIR}${/}vendor${/}docling${/}pdf2text-docling.py

*** Test Cases ***
Convertir todos los PDF a texto o copiar EPUB sin modificar
    [Documentation]    Convierte PDF a TXT por defecto y copia EPUB sin modificar a results/epub.
    ...    Usar --variable RICH_MARKDOWN:True para generar Markdown con imágenes y fórmulas.
    ${input_dir_exists}=    Run Keyword And Return Status
    ...    Directory Should Exist    ${INPUT_DIR}
    @{pdf_failures}=    Create List
    IF    ${input_dir_exists}
        @{input_files}=    List Files In Directory    ${INPUT_DIR}    absolute=True
        @{pdf_files}=    Evaluate
        ...    [path for path in $input_files if pathlib.Path(path).suffix.lower() == ".pdf"]
        ...    modules=pathlib
        @{epub_files}=    List Files In Directory    ${INPUT_DIR}    pattern=*.epub    absolute=True
        ${pdf_count}=    Get Length    ${pdf_files}
        ${epub_count}=    Get Length    ${epub_files}

        IF    ${pdf_count} > 0
            ${python}=    Evaluate    sys.executable    modules=sys
            File Should Exist    ${CONVERTER}
            ${rich_markdown_enabled}=    Convert To Boolean    ${RICH_MARKDOWN}
            @{converter_options}=    Create List
            IF    ${rich_markdown_enabled}
                ${pdf_output_folder}=    Set Variable    ${MARKDOWN_OUTPUT_FOLDER}
                ${pdf_output_extension}=    Set Variable    .md
                Append To List    ${converter_options}    --rich-markdown
            ELSE
                ${pdf_output_folder}=    Set Variable    ${OUTPUT_FOLDER}
                ${pdf_output_extension}=    Set Variable    .txt
            END
            Create Directory    ${pdf_output_folder}

            FOR    ${pdf}    IN    @{pdf_files}
                ${nombre}=    Evaluate    pathlib.Path($pdf).stem    modules=pathlib
                ${salida}=    Set Variable    ${pdf_output_folder}${/}${nombre}${pdf_output_extension}
                ${error}=    Convertir PDF si hace falta    ${python}    ${pdf}    ${salida}    @{converter_options}
                IF    $error
                    Append To List    ${pdf_failures}    ${error}
                    Log    ${error}    level=WARN    console=True
                END
            END
        END

        IF    ${epub_count} > 0
            Create Directory    ${EPUB_OUTPUT_FOLDER}
            FOR    ${epub}    IN    @{epub_files}
                ${nombre}=    Evaluate    pathlib.Path($epub).name    modules=pathlib
                ${salida_epub}=    Set Variable    ${EPUB_OUTPUT_FOLDER}${/}${nombre}
                Log    \nCopiando ${epub} -> ${salida_epub}    console=True
                Copy File    ${epub}    ${salida_epub}
            END
        END

        IF    ${pdf_count} == 0 and ${epub_count} == 0
            Log    \nNo se encontraron archivos PDF ni EPUB en ${INPUT_DIR}; no hay nada que procesar.    console=True
        END
    ELSE
        Log    \nNo existe la carpeta de archivos descifrados; se omite la conversión: ${INPUT_DIR}    console=True
    END

    ${failure_count}=    Get Length    ${pdf_failures}
    IF    ${failure_count} > 0
        ${failure_summary}=    Catenate    SEPARATOR=\n    @{pdf_failures}
        Fail    Fallaron ${failure_count} conversiones de PDF:\n${failure_summary}
    END

*** Keywords ***
Convertir PDF si hace falta
    [Arguments]    ${python}    ${pdf}    ${salida}    @{converter_options}
    ${salida_status}    ${salida_size}=    Run Keyword And Ignore Error
    ...    Get File Size    ${salida}
    IF    $salida_status == "PASS" and $salida_size > 0
        Log    \nOmitiendo ${pdf}: ya existe ${salida}    console=True
        RETURN    ${EMPTY}
    END

    Log    \n***Convirtiendo ${pdf} -> ${salida}***    console=True
    # El proceso hereda la consola para mostrar el progreso de Docling en directo.
    ${process_status}    ${exit_code}=    Run Keyword And Ignore Error
    ...    Evaluate
    ...    subprocess.call([$python, "-u", $CONVERTER, "--input", $pdf, "--output", $salida, *$converter_options], cwd=$ROOT_DIR)
    ...    modules=subprocess
    IF    $process_status == "FAIL"
        RETURN    No se pudo iniciar la conversión de ${pdf}: ${exit_code}
    END

    IF    ${exit_code} != 0
        RETURN    Falló la conversión de ${pdf} (código ${exit_code}). Consulta la salida de Docling en la consola.
    END

    ${salida_status}    ${salida_size}=    Run Keyword And Ignore Error
    ...    Get File Size    ${salida}
    IF    $salida_status == "FAIL"
        RETURN    La conversión de ${pdf} terminó sin generar ${salida}: ${salida_size}
    END
    IF    ${salida_size} == 0
        RETURN    La conversión de ${pdf} generó un archivo vacío: ${salida}
    END

    RETURN    ${EMPTY}
