# Reporting a vulnerability

Use GitHub private vulnerability reporting if available. Otherwise contact the maintainer email listed in aws_secrets_manager.gemspec. Include the affected version, impact and a reproduction using dummy values. Remove tokens, secret names, account identifiers, raw AWS responses and environment dumps.

Use narrowly scoped roles, select the required fields with only and prefer fetch for secrets that child processes should never inherit. Keep SDK wire tracing disabled in production. Review overwrite settings before enabling legacy loaders.
