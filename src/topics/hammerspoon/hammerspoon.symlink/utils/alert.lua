
-- Alerts and notifications
-----------------------------------------------
local alert = {}


function alert.onScreenNotification(message, useNotificationCenter, _subtitle, infoText, callback, duration)

  if useNotificationCenter == nil then useNotificationCenter = true end
  callback = callback or function() end
  duration = duration or 1

  if useNotificationCenter then
    local notification = hs.notify.new(callback)
    notification:title(message)
    -- notification:subtitle(subtitle) -- API call not working...
    notification:informativeText(infoText)
    notification:send()
  else
    hs.alert(message, duration)
  end

end

function alert.onScreen(message)
  alert.onScreenNotification(message)
end

function alert.simple(message, duration, displayIfNil)
  if not (message == nil and not displayIfNil) then
    hs.alert(message, duration or 1)
  end
end



----------------------------------------------------------------------------
return alert
