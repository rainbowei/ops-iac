# tfstate_backend

Create Terraform remote state backend resources:

- S3 bucket (versioning + encryption + public access block + deny non-TLS)
- DynamoDB table for state locking

This module is intended to be used as a **bootstrap** step before the rest of the Terragrunt stack, since the normal
Terragrunt `remote_state` backend requires the bucket/table to exist.

