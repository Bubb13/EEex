
(function()

	EEex_DisableCodeProtection()

	--[[
	+------------------------------------------------------------------------------------------------------------------+
	| Call a hook that tracks when scripting objects are updated                                                       |
	+------------------------------------------------------------------------------------------------------------------+
	|   [EEex.dll] CGameAIBase::Override_ApplyTriggers()                                                               |
	|   [EEex.dll] CGameAIBase::Override_SetTrigger(pTrigger: const CAITrigger*)                                       |
	|   [EEex.dll] CMessageSetLastObject::Override_Run()                                                               |
	|   [Lua] EEex_AIBase_LuaHook_OnScriptingObjectUpdated(aiBase: CGameAIBase, scriptingObject: EEex_ScriptingObject) |
	+------------------------------------------------------------------------------------------------------------------+
	--]]

	local override = function(label, replacementLabel)
		EEex_JITAt(EEex_Label(label), {"jmp #$(1) #ENDL", {EEex_Label(replacementLabel)}})
	end

	override("Hook-CGameAIBase::ApplyTriggers()-FirstInstruction", "CGameAIBase::Override_ApplyTriggers")
	override("Hook-CGameAIBase::SetTrigger()-FirstInstruction", "CGameAIBase::Override_SetTrigger")
	override("Hook-CMessageSetLastObject::Run()-FirstInstruction", "CMessageSetLastObject::Override_Run")

	--[[
	+-------------------------------------------------------------------------------------------------+
	| Keep event-trigger selectors (e.g. PartySlot1) from locking onto a previously resolved creature |
	+-------------------------------------------------------------------------------------------------+
	| The engine decodes m_triggerCause in place. Give it one copy per evaluation so the script's     |
	| selector survives, without changing how the original evaluator walks the event list.            |
	+-------------------------------------------------------------------------------------------------+
	--]]

	local triggerSize = CAITrigger.sizeof
	local triggerListHeadOffset = EEex_OffsetOf("CTypedPtrList<CPtrList,CAITrigger*>.m_pNodeHead")

	-- The first instruction saves RBX to its home slot and can be replayed without relocation.
	EEex_HookShimFunctionMaintainOriginal(EEex_Label("CAICondition::TriggerHolds"), 5, "CAICondition::TriggerHolds-Original", { [[
		test word ptr ds:[rdx+#OFFSET_OF(CAITrigger.m_triggerID)], 4000h
		jnz #L(CAICondition::TriggerHolds-Original)                  ; Status trigger
		cmp qword ptr ds:[r8+#$(1)], 0 ]], {triggerListHeadOffset}, [[ #ENDL
		je #L(CAICondition::TriggerHolds-Original)                   ; No events to decode

		#STACK_MOD(8)
		#MAKE_PROLOG(#$(1)) ]], {triggerSize + 24}, [[ #ENDL
		mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)], rcx          ; pThis
		mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-16)], r8          ; pTriggerList
		mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-24)], r9          ; pCaller

		lea rcx, qword ptr ss:[rsp+20h]                               ; Copy below the saved arguments
		call #L(CAITrigger::Construct(CAITrigger*))

		mov rcx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)]
		lea rdx, qword ptr ss:[rsp+20h]
		mov r8, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-16)]
		mov r9, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-24)]
		call #L(CAICondition::TriggerHolds-Original)
		mov dword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)], eax

		; Destroy the three CStrings owned by the copy, in reverse member order.
		lea rcx, qword ptr ss:[rsp+20h+#OFFSET_OF(CAITrigger.m_string2)]
		call #L(CString::Destruct)
		lea rcx, qword ptr ss:[rsp+20h+#OFFSET_OF(CAITrigger.m_string1)]
		call #L(CString::Destruct)
		lea rcx, qword ptr ss:[rsp+20h+#OFFSET_OF(CAITrigger.m_triggerCause.m_name)]
		call #L(CString::Destruct)

		mov eax, dword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)]
		#DESTROY_PROLOG
		ret
	]] })

	EEex_EnableCodeProtection()

end)()
