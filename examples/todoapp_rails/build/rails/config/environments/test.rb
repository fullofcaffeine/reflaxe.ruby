Rails.application.configure do
  config.active_job.queue_adapter = :test
  config.action_mailer.delivery_method = :test
end
