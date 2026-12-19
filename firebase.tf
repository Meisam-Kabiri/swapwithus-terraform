# ------------------------------------------------------------------------------
# Firebase & Cloud Firestore Management for swapwithus-project
# ------------------------------------------------------------------------------

# 1. Enable Firebase Service on GCP Project
resource "google_firebase_project" "default" {
  provider = google-beta
  project  = var.project_id
}

# 2. Provision Cloud Firestore Database
resource "google_firestore_database" "database" {
  provider                    = google-beta
  project                     = var.project_id
  name                        = "firestore-messages-databases"
  location_id                 = var.region
  type                        = "FIRESTORE_NATIVE"
  concurrency_mode            = "PESSIMISTIC"
  app_engine_integration_mode = "DISABLED"
  deletion_policy             = "ABANDON"
}

# 3. Firestore Security Ruleset
resource "google_firebaserules_ruleset" "firestore" {
  project = var.project_id

  source {
    files {
      name    = "firestore.rules"
      content = file("${path.module}/firestore.rules")
    }
  }

  depends_on = [google_firestore_database.database]
}

# 4. Release Ruleset to Cloud Firestore
resource "google_firebaserules_release" "firestore_release" {
  project      = var.project_id
  name         = "cloud.firestore/firestore-messages-databases"
  ruleset_name = google_firebaserules_ruleset.firestore.name
}

# 4b. Chats of deleted accounts are deleted by Firestore itself (TTL)
# When someone deletes their account, the backend sets expire_at (now + 90 days) on each of their
# conversations and on every message in them (app/services/chat_cleanup.py). Firestore deletes a
# document after its expire_at, usually within 24 hours. TTL never deletes subcollections, which
# is why every message carries its own date. Field settings apply to the collection group, so
# "messages" covers the messages of every conversation.
# index_config {} = no index on expire_at: nothing queries it, and it saves write costs.
resource "google_firestore_field" "conversations_ttl" {
  project    = var.project_id
  database   = google_firestore_database.database.name
  collection = "conversations"
  field      = "expire_at"

  ttl_config {}
  index_config {}
}

resource "google_firestore_field" "messages_ttl" {
  project    = var.project_id
  database   = google_firestore_database.database.name
  collection = "messages"
  field      = "expire_at"

  ttl_config {}
  index_config {}
}

# 5. Firebase Auth Authorized Domains Whitelist
resource "google_identity_platform_config" "identity_config" {
  project = var.project_id

  authorized_domains = [
    "localhost",
    "swapwithus-project.firebaseapp.com",
    "swapwithus-project.web.app",
    "swapwithus.com",
    "auth.expo.io",
    "94.252.13.138",
    "www.swapwithus.com",
    "cdn.swapwithus.com"
  ]
}

# 6. Firebase Web App Registration
resource "google_firebase_web_app" "web_app" {
  provider     = google-beta
  project      = var.project_id
  display_name = "swapwithus-web"

  depends_on = [google_firebase_project.default]
}



