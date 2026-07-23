# Load all runtime collectors
for _c in system cpu memory storage network services logs health; do
    # shellcheck disable=SC1091
    . "${GLINT_ROOT}/lib/collectors/${_c}/load.sh"
done
