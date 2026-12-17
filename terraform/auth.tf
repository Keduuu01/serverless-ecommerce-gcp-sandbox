# Identity Platform replaces Cognito
resource "google_identity_platform_config" "main" {
  sign_in {
    email {
      enabled           = true
      password_required = true
    }
  }
}

resource "google_apikeys_key" "web" {
  name         = "${local.name}-web-${random_id.suffix.hex}"
  display_name = "Mastermind Books web"
  restrictions {
    api_targets { service = "identitytoolkit.googleapis.com" }
    api_targets { service = "securetoken.googleapis.com" }
  }
}
