# Cloud Storage bucket for listing images
resource "google_storage_bucket" "listing_images" {
  name          = var.storage_bucket_name
  location      = local.storage_location
  storage_class = "STANDARD"

  uniform_bucket_level_access = true

  # No CORS configuration (doesn't exist in GCP)
  # No lifecycle rules (doesn't exist in GCP)
}

# Cloud Storage bucket for private chat media in Europe (Finland 🇫🇮)
resource "google_storage_bucket" "chat_media" {
  name          = "swapwithus-chat-media"
  location      = var.region
  storage_class = "STANDARD"

  uniform_bucket_level_access = true
}

# Private bucket for profile photos (a face is personal data). Never served by the CDN: the
# backend gives a 1-hour signed link only to someone allowed to see the photo.
resource "google_storage_bucket" "profile_photos" {
  name          = "swapwithus-profile-photos"
  location      = var.region
  storage_class = "STANDARD"

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
}


# Bucket IAM - Allow public read if needed
# resource "google_storage_bucket_iam_member" "public_read" {
#   bucket = google_storage_bucket.listing_images.name
#   role   = "roles/storage.objectViewer"
#   member = "allUsers"
# }
