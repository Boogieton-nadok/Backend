package com.boogieton.nadok.domain.emotion.web.dto;

import lombok.Builder;
import lombok.Getter;

import java.time.LocalDateTime;

@Getter
@Builder
public class EmotionResultRes {
    private Long inputId;
    private Long resultId;
    private CharacterInfo character;
    private LocalDateTime createdAt;
    /** true면 AI 분석 실패로 무작위 캐릭터가 선택된 결과 */
    private Boolean fallback;

    @Getter
    @Builder
    public static class CharacterInfo {
        private Long characterId;
        private String characterName;
        private String author;
        private String characterImgUrl;
        private String characterThumbUrl;
        private String bookQuote;
        private String methodReason;
    }
}
