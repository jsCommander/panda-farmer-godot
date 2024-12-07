extends BaseEventBus

enum Type {
    STAR_COUNT_CHANGED
}

func _get_event_name(type: int) -> String:
    return Utils.get_enum_key_name(Type, type)
