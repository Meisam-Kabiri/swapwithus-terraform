# -------------------------------
# Cloud Run Job - database migrations (alembic upgrade head)
#
# The backend deploy (deploy.yml in swapwithus-backend) points this job at the new release image
# and runs it before deploying the service. It reaches Cloud SQL through the private Cloud SQL
# connection, like the service, so nobody connects to the production database from home and the
# home IP in cloud-sql.tf isn't needed for migrations.
# -------------------------------

resource "google_cloud_run_v2_job" "migrate" {
  name     = "swapwithus-migrate"
  location = local.cloud_run_region

  template {
    template {
      service_account = google_service_account.backend_service.email
      max_retries     = 0 # a failed migration must stop the deploy, not run again
      timeout         = "600s"

      containers {
        image   = "gcr.io/${var.project_id}/swapwithus-backend:latest"
        command = ["alembic"]
        args    = ["upgrade", "head"]

        env {
          name  = "SWAPWITHUS_DATABASE_NAME"
          value = var.database_name
        }

        env {
          name  = "SWAPWITHUS_DB_USER"
          value = var.db_user
        }

        # A directory: alembic/env.py connects through the Cloud SQL socket in it
        env {
          name  = "SWAPWITHUS_DB_HOST"
          value = "/cloudsql/${var.project_id}:${local.sql_region}:${var.sql_instance_name}"
        }

        env {
          name = "SWAPWITHUS_DB_PASSWORD"
          value_source {
            secret_key_ref {
              secret  = google_secret_manager_secret.db_password.secret_id
              version = "latest"
            }
          }
        }

        volume_mounts {
          name       = "cloudsql"
          mount_path = "/cloudsql"
        }
      }

      volumes {
        name = "cloudsql"
        cloud_sql_instance {
          instances = ["${var.project_id}:${local.sql_region}:${var.sql_instance_name}"]
        }
      }
    }
  }

  lifecycle {
    ignore_changes = [
      client,
      client_version,
      # Each deploy sets the release image (deploy.yml). Without this, terraform apply would
      # point the job back at :latest.
      template[0].template[0].containers[0].image,
    ]
  }

  depends_on = [
    google_sql_database_instance.main,
    google_secret_manager_secret.db_password,
  ]
}
