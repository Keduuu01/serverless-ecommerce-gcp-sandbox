locals {
  name = "mastermind"
}

# Firestore replaces DynamoDB.
# The database itself is created by scripts/bootstrap.sh: the sandbox account that
# GitHub Actions uses cannot create Firestore databases, but it can use them.

resource "google_firestore_field" "cart_ttl" {
  database   = local.name
  collection = "carts"
  field      = "expire_at"
  ttl_config {}
}

# Suffix for names that cannot be reused straight after deletion
resource "random_id" "suffix" {
  byte_length = 3
}
