#!/bin/bash
set -euo pipefail
for user_var in $(compgen -v | grep '_DB_USER$' | sort); do
	prefix="${user_var%_DB_USER}"

	pass_var="${prefix}_DB_PASSWD"
	name_var="${prefix}_DB_NAME"

	user="${!user_var}"
	pass="${!pass_var}"
	db="${!name_var}"
	
	: "${user:?$user_var vazio}"
	: "${pass:?$pass_var vazio}"
	: "${db:?$name_var vazio}"

	psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
	CREATE USER ${user} WITH PASSWORD '${pass}';
	CREATE DATABASE ${db} OWNER ${user};
	GRANT ALL PRIVILEGES ON DATABASE ${db} TO ${user};
EOSQL
done
