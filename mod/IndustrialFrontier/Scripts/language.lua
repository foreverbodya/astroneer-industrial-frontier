-- Cache per module. Match the game language at startup, with English fallback.
local ru
return function(en,localText)
  if ru==nil then
    if not StaticFindObject then return en end
    local lib=StaticFindObject("/Script/Engine.Default__KismetInternationalizationLibrary")
    if not lib:IsValid() then return en end
    ru=lib:GetCurrentLanguage():ToString():sub(1,2)=="ru"
  end
  if ru then return localText end
  return en
end
