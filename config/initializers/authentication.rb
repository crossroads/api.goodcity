require 'goodcity/authentication/strategies/pin_strategy'
require 'goodcity/authentication/strategies/pin_jwt_strategy'

# AuthenticationService is autoloaded (app/services), so register strategies in to_prepare: Zeitwerk forbids
# autoloading reloadable constants while initializers run, and to_prepare re-registers them after a code reload.
Rails.application.config.to_prepare do
  AuthenticationService::Strategies.add(:pin,     Goodcity::Authentication::Strategies::PinStrategy)
  AuthenticationService::Strategies.add(:pin_jwt, Goodcity::Authentication::Strategies::PinJwtStrategy)

  AuthenticationService::Strategies.default_strategy(:pin)
end
