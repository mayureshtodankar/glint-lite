# Shared HTML and JSON escaping helpers.

shared_html_escape() {
    printf '%s' "$1" | sed \
        -e 's/&/\&amp;/g' \
        -e 's/</\&lt;/g' \
        -e 's/>/\&gt;/g' \
        -e "s/'/\&#39;/g" \
        -e 's/"/\&quot;/g'
}

shared_html_attr_escape() {
    _value=""

    _value=$(shared_html_escape "$1")
    printf '%s' "$_value" | tr '\n\r\t' ' '
}

shared_json_escape() {
    printf '%s' "$1" | awk '
        BEGIN { ORS = "" }
        {
            gsub(/\\/, "\\\\")
            gsub(/"/, "\\\"")
            gsub(/\t/, "\\t")
            gsub(/\r/, "\\r")
            if (NR > 1) printf "\\n"
            printf "%s", $0
        }'
}
