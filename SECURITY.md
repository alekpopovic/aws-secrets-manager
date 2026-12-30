# Reporting a vulnerability

[Report vulnerabilities privately](https://github.com/alekpopovic/aws-secrets-manager/security/advisories/new). Keep sensitive reports out of public issues and discussions. If you cannot access the form, contact the maintainer email listed in aws_secrets_manager.gemspec. Include the affected version, impact and a reproduction using dummy values. Remove tokens, secret names, account identifiers, raw AWS responses and environment dumps.

Use narrowly scoped roles, select the required fields with only and prefer fetch for secrets that child processes should never inherit. Keep SDK wire tracing disabled in production. Review overwrite settings before enabling legacy loaders.
