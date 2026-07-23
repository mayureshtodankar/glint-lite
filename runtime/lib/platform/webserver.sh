# Web server abstraction dispatch

webserver_service() {
    case "$(detect_web_server)" in
        lighttpd) lighttpd_service_name ;;
        nginx) nginx_service_name ;;
        apache) apache_service_name ;;
        *) printf '' ;;
    esac
}

webserver_configtest() {
    case "$(detect_web_server)" in
        lighttpd) lighttpd_configtest ;;
        nginx) nginx_configtest ;;
        apache) apache_configtest ;;
        *) return 1 ;;
    esac
}

webserver_reload() {
    case "$(detect_web_server)" in
        lighttpd) lighttpd_reload ;;
        nginx) nginx_reload ;;
        apache) apache_reload ;;
        *) return 1 ;;
    esac
}

webserver_document_root() {
    case "$(detect_web_server)" in
        lighttpd) lighttpd_document_root ;;
        nginx) nginx_document_root ;;
        apache) apache_document_root ;;
        *) printf '' ;;
    esac
}

webserver_config_dirs() {
    case "$(detect_web_server)" in
        lighttpd) lighttpd_config_dirs ;;
        nginx) nginx_config_dirs ;;
        apache) apache_config_dirs ;;
    esac
}
