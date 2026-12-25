class SupportGateway
  TIMEOUT_SECONDS = 10

  class Error < StandardError
    attr_reader :status

    def initialize(message, status = :bad_gateway)
      @status = status
      super(message)
    end
  end

  def self.post(path, payload = {})
    body = payload.to_json
    response = HTTParty.post(
      "#{ENV.fetch('GATEWAY_INTERNAL_URL')}#{path}",
      body: body,
      headers: signed_headers(body),
      timeout: TIMEOUT_SECONDS,
      format: :plain
    )
    return response if response.success?

    status = response.code == 503 ? :service_unavailable : :bad_gateway
    raise Error.new("Gateway request #{path} failed with HTTP #{response.code}", status)
  rescue Timeout::Error
    raise Error.new("Gateway request #{path} timed out", :gateway_timeout)
  rescue SocketError, SystemCallError, EOFError, HTTParty::Error => e
    raise Error, "Gateway request #{path} failed with #{e.class}"
  end

  # The same signature as on agent bot webhooks (Webhooks::Trigger).
  def self.signed_headers(body)
    timestamp = Time.now.to_i.to_s
    signature = OpenSSL::HMAC.hexdigest('SHA256', ENV.fetch('CHATWOOT_WEBHOOK_SECRET'), "#{timestamp}.#{body}")
    {
      'Content-Type' => 'application/json',
      'X-Chatwoot-Timestamp' => timestamp,
      'X-Chatwoot-Signature' => "sha256=#{signature}"
    }
  end
  private_class_method :signed_headers
end
